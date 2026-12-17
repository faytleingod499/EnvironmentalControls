extends Node
# The mod's own sky: a dome drawn behind everything, plus matching light and fog colors.
# One number drives it all, the hour of the day (0-24). "day" and "night" are fixed hours, "time" is the
# player's own clock, and moving between them sweeps the hour, so you pass through sunset or sunrise.

const SUNRISE = 6.5           # the sun is on the horizon at 6:30 and 18:30
const DAY_HOUR = 11.0
const NIGHT_HOUR = 0.5
const SWEEP_SECONDS = 10.0    # for half a day; shorter hops take less

# Looks by sun height. ambient / energy light the world, sun is the game's "negative" light (it darkens).
const KEYS = [
	{"e": -0.30, "zenith": "040818", "horizon": "14213f", "ambient": "8aa2e0", "energy": 0.66, "shade": 0.05, "cloud": "2b3656", "under": "111830", "stars": 1.0},
	{"e": -0.12, "zenith": "0f1a45", "horizon": "3d3566", "ambient": "9a9bd8", "energy": 0.70, "shade": 0.07, "cloud": "54497c", "under": "241f46", "stars": 0.55},
	{"e": 0.02,  "zenith": "2c4486", "horizon": "f5824a", "ambient": "f2b9a8", "energy": 0.86, "shade": 0.10, "cloud": "ffab72", "under": "7a4670", "stars": 0.04},
	{"e": 0.20,  "zenith": "2563b8", "horizon": "f8c794", "ambient": "ffe0bc", "energy": 0.95, "shade": 0.12, "cloud": "ffe9cf", "under": "b59aa6", "stars": 0.0},
	{"e": 0.50,  "zenith": "0848ad", "horizon": "86bdee", "ambient": "fff1dc", "energy": 1.00, "shade": 0.12, "cloud": "ffffff", "under": "a9bfdc", "stars": 0.0},
]
const DAWN_TINT = Color("ff9d94")   # sunrise is pinker than sunset

var mode = "game"
var clouds = true
var aurora = true
var hour = DAY_HOUR
var sweep_from = 0.0
var sweep_by = 0.0
var sweep_t = 1.0
var sweep_len = 1.0
var clock_override = -1.0     # tests only

var dome = null
var material = null
var noise_texture = null
var world_env = null
var saved = {}


func _ready():
	process_priority = 100    # after the game's own sky script, and after other mods' tints


func set_mode(new_mode, instant = false):
	if new_mode == mode:
		return
	var was = mode
	mode = new_mode
	if mode == "game":
		_give_back()
		return
	var target = _target_hour()
	if was == "game" or instant:
		hour = target
		sweep_t = 1.0
		return
	sweep_from = hour
	sweep_by = fposmod(target - hour, 24.0)
	# between day and night, run forward like real time (to night by sunset, to day by sunrise);
	# otherwise take the short way round
	var crossing = (sun_height(hour) > 0.0) != (sun_height(target) > 0.0)
	if not crossing and sweep_by > 12.0:
		sweep_by -= 24.0
	sweep_len = max(1.5, abs(sweep_by) / 12.0 * SWEEP_SECONDS)
	sweep_t = 0.0


func _now():
	if clock_override >= 0.0:
		return clock_override
	var t = OS.get_time()
	return t.hour + t.minute / 60.0 + t.second / 3600.0


func _target_hour():
	if mode == "day":
		return DAY_HOUR
	if mode == "night":
		return NIGHT_HOUR
	return _now()


func advance(delta):
	if mode == "game":
		return
	if sweep_t < 1.0:
		sweep_t = min(1.0, sweep_t + delta / sweep_len)
		var eased = sweep_t * sweep_t * (3.0 - 2.0 * sweep_t)
		# the real clock moves on during a sweep; steer towards where it is now
		var by = sweep_by
		if mode == "time":
			by += wrapf(_now() - (sweep_from + sweep_by), -12.0, 12.0)
		hour = fposmod(sweep_from + by * eased, 24.0)
	else:
		hour = _target_hour()


func sun_height(at_hour):
	return sin((at_hour - SUNRISE) / 24.0 * TAU)


func look(at_hour):
	var e = sun_height(at_hour)
	var low = KEYS[0]
	var high = KEYS[0]
	var t = 0.0
	for i in KEYS.size():
		high = KEYS[i]
		if e <= KEYS[i].e:
			if i > 0:
				low = KEYS[i - 1]
				t = (e - low.e) / (high.e - low.e)
			else:
				low = high
			break
		low = KEYS[i]
		t = 0.0
	var result = {}
	for key in high.keys():
		if typeof(high[key]) == TYPE_STRING:
			result[key] = Color(low[key]).linear_interpolate(Color(high[key]), t)
		else:
			result[key] = lerp(low[key], high[key], t)
	var rising = cos((at_hour - SUNRISE) / 24.0 * TAU) > 0.0
	if rising:
		var dawn = clamp(1.0 - abs(e - 0.02) / 0.2, 0.0, 1.0)
		result.horizon = result.horizon.linear_interpolate(DAWN_TINT, dawn * 0.7)
	return result


func _physics_process(_delta):
	apply()


# Called by main.gd with the game's WorldEnvironment node.
func apply():
	if mode == "game" or world_env == null or not is_instance_valid(world_env) or world_env.environment == null:
		return
	if dome == null or not is_instance_valid(dome):
		_build_dome()
	var env = world_env.environment
	if saved.empty():
		saved = {"env": env, "contribution": env.ambient_light_sky_contribution, "energy": env.ambient_light_energy, "fog_sun": env.fog_sun_color}

	var now = look(hour)
	var raining = world_env.rain == true
	var horizon = now.horizon
	var ambient = now.ambient
	var energy = now.energy
	if raining:               # a rain cloud overhead still grays things, at the right brightness for the hour
		var bright = now.horizon.v
		horizon = Color(0.47, 0.53, 0.54) * bright
		horizon.a = 1.0
		energy *= 0.75

	if aurora and not raining:
		ambient = ambient.linear_interpolate(Color("7fe6b4"), 0.14 * smoothstep(0.55, 0.95, now.stars))
	env.ambient_light_sky_contribution = 0.0
	env.ambient_light_energy = energy
	env.ambient_light_color = ambient
	env.background_color = horizon
	env.fog_color = horizon
	env.fog_sun_color = horizon
	world_env.des_color = ambient     # so the game's easing does not pull the other way
	var sun_light = world_env.get_node_or_null("DirectionalLight")
	if sun_light != null:
		sun_light.light_energy = now.shade
		world_env.des_light = now.shade

	var angle = (hour - SUNRISE) / 24.0 * TAU
	var sun = Vector3(cos(angle), sin(angle) * 0.75, -0.55).normalized()
	var moon = Vector3(-cos(angle) * 0.6 - 0.25, -sin(angle) * 0.55, -0.8).normalized()
	material.set_shader_param("zenith", now.zenith)
	material.set_shader_param("horizon", now.horizon)
	material.set_shader_param("cloud_light", now.cloud)
	material.set_shader_param("cloud_shade", now.under)
	material.set_shader_param("sun_dir", sun)
	material.set_shader_param("moon_dir", moon)
	material.set_shader_param("stars", now.stars)
	material.set_shader_param("cloud_amount", 1.0 if clouds else 0.0)
	material.set_shader_param("aurora", 1.0 if aurora else 0.0)
	material.set_shader_param("overcast", 1.0 if raining else 0.0)
	material.set_shader_param("overcast_color", horizon)
	material.set_shader_param("star_turn", hour / 24.0 * TAU * 0.25)


func _build_dome():
	if noise_texture == null:
		var noise = OpenSimplexNoise.new()
		noise.seed = 4127
		noise.octaves = 5
		noise.period = 96.0
		noise.persistence = 0.55
		var image = noise.get_seamless_image(512)
		noise_texture = ImageTexture.new()
		noise_texture.create_from_image(image, Texture.FLAG_FILTER | Texture.FLAG_REPEAT | Texture.FLAG_MIPMAPS)
	var shader = Shader.new()
	shader.code = SHADER
	material = ShaderMaterial.new()
	material.shader = shader
	material.render_priority = -100
	material.set_shader_param("noise", noise_texture)
	var ball = SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 32
	ball.rings = 16
	dome = MeshInstance.new()
	dome.name = "EnvironmentalControlsSky"
	dome.mesh = ball
	dome.material_override = material
	dome.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	dome.extra_cull_margin = 16000.0      # the shader puts it around the camera, so never cull it
	world_env.add_child(dome)


# Back to the game's own sky.
func _give_back():
	if dome != null and is_instance_valid(dome):
		dome.queue_free()
	dome = null
	material = null
	if not saved.empty():
		var env = saved.env
		env.ambient_light_sky_contribution = saved.contribution
		env.ambient_light_energy = saved.energy
		env.fog_sun_color = saved.fog_sun
		saved = {}
		if world_env != null and is_instance_valid(world_env):
			world_env._rain_env(world_env.rain, true)


func _exit_tree():
	_give_back()
	mode = "game"
	noise_texture = null       # never keep a texture alive into shutdown


const SHADER = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

uniform sampler2D noise;
uniform vec4 zenith : hint_color;
uniform vec4 horizon : hint_color;
uniform vec4 cloud_light : hint_color;
uniform vec4 cloud_shade : hint_color;
uniform vec4 overcast_color : hint_color;
uniform vec3 sun_dir;
uniform vec3 moon_dir;
uniform float stars;
uniform float cloud_amount;
uniform float overcast;
uniform float star_turn;
uniform float aurora;

varying vec3 ray;

void vertex() {
	ray = VERTEX;
	vec4 p = PROJECTION_MATRIX * vec4(mat3(INV_CAMERA_MATRIX) * VERTEX * 100.0, 1.0);
	POSITION = vec4(p.xy, p.w * 0.99999, p.w);
	VERTEX = vec3(0.0);    // the fog goes by VERTEX: at the camera there is none, so the sky stays clear
}

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float star_layer(vec3 d, float scale, float share, float time) {
	vec3 p = d * scale;
	vec3 cell = floor(p);
	float h = hash(cell);
	if (h < 1.0 - share) {
		return 0.0;
	}
	vec3 center = vec3(hash(cell + 3.1), hash(cell + 7.7), hash(cell + 13.3)) * 0.5 + 0.25;
	float dot_shape = smoothstep(0.42, 0.05, length(fract(p) - center));
	float twinkle = 0.8 + 0.2 * sin(time * (1.0 + h * 3.0) + h * 80.0);
	return dot_shape * (0.35 + 0.65 * hash(cell + 21.0)) * twinkle;
}

float cloud_density(vec2 uv) {
	float body = texture(noise, uv).r;
	float detail = texture(noise, uv * 3.7 + vec2(0.37, 0.11)).r - 0.5;
	float patches = texture(noise, uv * 0.31 + vec2(0.63, 0.29)).r - 0.5;
	return body + detail * 0.45 + patches * 0.35;
}

float smooth_erf(float x) {
	return tanh(x * (1.1283792 + 0.1009 * x * x));
}

// the noise read with smoothed steps between its pixels, so stretched across the sky it has no creases
float smooth_level(vec2 uv, float level) {
	float size = 512.0 / exp2(level);
	vec2 x = uv * size + 0.5;
	vec2 i = floor(x);
	vec2 f = x - i;
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return textureLod(noise, (i + f - 0.5) / size, level).r;
}

// blurrier further away, blended between the two nearest blur levels so there are no rings
float smooth_noise(vec2 uv, float lod) {
	float low = floor(lod);
	float a = smooth_level(uv, low);
	if (lod - low < 0.001) {
		return a;
	}
	return mix(a, smooth_level(uv, low + 1.0), lod - low);
}

// a ribbon's brightness (a bell curve around phase c, width w) averaged over phases a..b
float band_average(float a, float b, float c, float w) {
	float x0 = (a - c) / w;
	float x1 = (b - c) / w;
	if (abs(x1 - x0) < 0.05) {
		float xm = (x0 + x1) * 0.5;
		return exp(-xm * xm);
	}
	return (smooth_erf(x1) - smooth_erf(x0)) * 0.8862269 / (x1 - x0);
}

// where the ribbons are, as a number that rises by one from ribbon to ribbon, at height f (0 foot, 1 top)
float aurora_phase(vec2 base, float f, float t, float soft) {
	vec2 p = base * (1.0 + f * 1.8);
	// the noise wanders back and forth on slow, unrelated paths, so the ribbons move in random ways
	// instead of marching across the sky
	vec2 slow = vec2(sin(t * 0.011) * 0.6 + sin(t * 0.0037) * 1.1, cos(t * 0.009) * 0.7 + sin(t * 0.0029) * 0.9);
	vec2 quick = vec2(sin(t * 0.031) * 0.9 + sin(t * 0.017) * 0.7, cos(t * 0.027) * 0.8 + sin(t * 0.013) * 1.0);
	float sway = smooth_noise(p * 0.035 + slow + vec2(0.0, 0.37), soft);
	float fold = smooth_noise(p * 0.075 + quick, soft);
	// ribbons sit closer together overhead and further apart towards the horizon, so there is always
	// light above you without far-off ribbons piling up into stacked sheets
	vec2 q = p / (1.0 + length(p) * 0.12);
	return q.y * 0.32 + (sway - 0.5) * 2.6 + (fold - 0.5) * 1.2;
}

void fragment() {
	// the exact view direction for this pixel (the ball's flat triangles would leave creases)
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 1.0, 1.0);
	vec3 d = normalize(mat3(CAMERA_MATRIX) * (view.xyz / view.w));
	float up = max(d.y, 0.0);
	vec3 color = mix(horizon.rgb, zenith.rgb, pow(smoothstep(0.0, 0.75, up), 0.6));

	// warm glow around a low sun
	float toward_sun = max(dot(d, sun_dir), 0.0);
	float low_sun = 1.0 - smoothstep(0.0, 0.45, abs(sun_dir.y));
	color += vec3(1.0, 0.35, 0.08) * pow(toward_sun, 5.0) * low_sun * (1.0 - smoothstep(0.0, 0.5, up)) * 0.7;

	// stars and the Milky Way
	if (stars > 0.001) {
		float c = cos(star_turn);
		float s = sin(star_turn);
		vec3 q = vec3(c * d.x - s * d.z, d.y, s * d.x + c * d.z);
		vec3 pole = normalize(vec3(0.75, 0.55, 0.36));
		vec3 east = normalize(cross(pole, vec3(0.0, 1.0, 0.0)));
		vec3 north = cross(east, pole);
		float across = dot(q, pole);
		float along = atan(dot(q, north), dot(q, east)) / 6.2831853;
		float band = exp(-across * across * 16.0);
		float cloudy = textureLod(noise, vec2(along * 3.0, across * 1.3), 0.0).r;
		float fine = textureLod(noise, vec2(along * 9.0, across * 4.0 + 0.4), 0.0).r;
		float lane = textureLod(noise, vec2(along * 4.0 + 0.2, across * 3.0 + 0.7), 0.0).r;
		float glow = band * smoothstep(0.25, 0.8, cloudy * 0.65 + fine * 0.35);
		glow *= 1.0 - 0.75 * smoothstep(0.48, 0.68, lane) * exp(-across * across * 60.0);
		vec3 tint = mix(vec3(0.20, 0.27, 0.55), vec3(0.75, 0.58, 0.55), exp(-across * across * 45.0) * fine);
		float field = star_layer(q, 130.0, 0.035, TIME) + star_layer(q, 260.0, 0.04, TIME) * 0.7;
		field += star_layer(q, 330.0, 0.22, TIME) * band * 0.8;
		float horizon_fade = smoothstep(-0.02, 0.2, d.y);
		color += (tint * glow * 0.42 + vec3(0.9, 0.93, 1.0) * field) * stars * horizon_fade;
	}

	// northern lights: tall curtains of light 100-250 km up, all across the sky.
	// Each layer is the sky at one height. A ribbon at the same ground spot shows in every layer, so the
	// layers stand it up into a curtain, and detail on the ground becomes rays that point to the zenith.
	// Each layer's ribbon is widened to reach the next layer, so the layers blend with no lines or grain.
	float glow_up = aurora * smoothstep(0.55, 0.95, stars);
	if (glow_up > 0.001 && d.y > 0.01) {
		float t = TIME;
		vec2 base = d.xz / d.y;
		float reach = length(base);
		float soft = clamp(log2(1.0 + reach) * 1.6, 0.0, 6.0);   // blurrier noise far away, no sparkle
		float width = 0.05 + reach * 0.004;
		// how big one pixel is here (worked out, so it is smooth everywhere)
		float pixel_angle = 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
		float pixel_base = pixel_angle * (1.0 + reach * reach);
		// rays: streaks that all point to the zenith, like tall rays seen from below,
		// blurred to the pixel size so they never shimmer into fine crossing lines
		float around = atan(base.y, base.x) / 6.2831853;
		float turn_per_pixel = pixel_angle / (6.2831853 * max(sqrt(1.0 - d.y * d.y), 0.05));
		float fine_lod = clamp(log2(max(turn_per_pixel * 40.0 * 512.0 * 1.5, 1.0)), 0.0, 8.0);
		float wide_lod = clamp(log2(max(turn_per_pixel * 12.0 * 512.0 * 1.5, 1.0)), 0.0, 8.0);
		float along = log2(1.0 + reach) * 0.04;
		float fine_rays = smooth_noise(vec2(around * 40.0 + t * 0.004, along - t * 0.01), fine_lod);
		float wide_rays = smooth_noise(vec2(around * 12.0 - t * 0.003, 0.55 + along), wide_lod);
		float rays = mix(0.42, 1.0, smoothstep(0.32, 0.68, fine_rays * 0.55 + wide_rays * 0.45));
		rays = mix(rays, 0.8, 1.0 - smoothstep(0.1, 0.6, reach));
		vec3 sum = vec3(0.0);
		float df = 1.0 / 48.0;
		float now_phase = aurora_phase(base, 0.0, t, soft);
		for (int i = 0; i < 48; i++) {
			float f = float(i) * df;                // 0 at the curtain's foot, 1 at its top
			float next_phase = aurora_phase(base, f + df, t, soft);
			float span = next_phase - now_phase;
			// never sharper than a pixel: smooth edges instead of stair steps and thin lines
			float pixel = pixel_base * (1.0 + 1.8 * (f + df)) * 0.45 * 1.3;
			float wide = max(width, pixel);
			float keep = width / wide;     // a widened ribbon is dimmer, so the same light is spread out
			float spread = smoothstep(0.1, 0.6, abs(span) / wide);
			float halo_w = max(0.25, pixel);
			float first = ceil(min(now_phase, next_phase) - 1.25) + 0.5;
			float last = max(now_phase, next_phase) + 0.75;
			for (int k = 0; k < 5; k++) {
				float c = first + float(k);         // the middle of one ribbon
				if (c > last) {
					break;
				}
				// the ribbon and its soft glow, both averaged over the stretch between this layer and the
				// next, so the layers join into one continuous sheet of light
				float glow = band_average(now_phase, next_phase, c, wide) * keep
					+ 0.04 * band_average(now_phase, next_phase, c, halo_w) * (0.25 / halo_w);
				// height and color from where the ribbon really crosses, so nothing steps from layer to layer
				float cross_at = clamp((c - now_phase) / (abs(span) < 0.00001 ? 0.00001 : span), 0.0, 1.0);
				float fh = f + df * mix(0.5, cross_at, spread);
				vec2 p = base * (1.0 + fh * 1.8);
				float height = smoothstep(0.0, 0.07, fh) * exp(-fh * 2.4);
				float seed = fract(sin(c * 12.9898) * 43758.5453);
				// every ribbon stays lit; its brightness only flickers gently in place
				float life = 0.78 + 0.22 * sin(t * 0.37 + seed * 40.0 + p.x * 0.05) * sin(t * 0.23 + seed * 17.0 - p.x * 0.04);
				float present = 0.6 + 0.4 * fract(seed * 3.7);
				vec3 foot = mix(vec3(0.10, 1.0, 0.55), vec3(0.22, 1.0, 0.40), seed);
				vec3 top = mix(vec3(0.20, 0.35, 1.0), vec3(0.50, 0.25, 1.0), fract(seed * 7.3));
				vec3 tone = mix(foot, top, smoothstep(0.3, 0.9, fh));
				sum += tone * glow * rays * life * height * present;
			}
			now_phase = next_phase;
		}
		// strong light saturates towards a bright mint core, like the real thing
		vec3 light = sum * 0.40 * glow_up * smoothstep(0.05, 0.3, d.y);
		// strong light saturates smoothly: bright mint at most, never flat white
		float strength = max(max(light.r, light.g), light.b);
		float shown = 0.92 * (1.0 - exp(-strength * 1.5));
		vec3 vivid = light / max(strength, 0.0001) * shown;
		vivid += vec3(0.30, 0.32, 0.30) * smoothstep(0.55, 0.92, shown) * shown;
		light = vec3(min(strength, 1.0));
		color = color * (1.0 - 0.35 * light.g) + vivid;
	}

	// sun
	float sun_angle = acos(clamp(dot(d, sun_dir), -1.0, 1.0));
	float sun_up = smoothstep(-0.12, 0.02, sun_dir.y);
	vec3 sun_color = mix(vec3(1.0, 0.45, 0.12), vec3(1.0, 0.93, 0.72), smoothstep(0.0, 0.35, sun_dir.y));
	color += sun_color * (exp(-sun_angle * 13.0) * 0.55) * sun_up;
	color = mix(color, sun_color * 1.6, smoothstep(0.036, 0.032, sun_angle) * sun_up);

	// moon, with seas and craters
	float moon_up = smoothstep(-0.05, 0.08, moon_dir.y) * smoothstep(0.0, 0.5, stars);
	float moon_angle = acos(clamp(dot(d, moon_dir), -1.0, 1.0));
	color += vec3(0.28, 0.38, 0.65) * exp(-moon_angle * 14.0) * 0.45 * moon_up;
	float radius = 0.045;
	if (moon_angle < radius * 1.1) {
		vec3 right = normalize(cross(moon_dir, vec3(0.0, 1.0, 0.0)));
		vec3 top = cross(right, moon_dir);
		vec2 m = vec2(dot(d, right), dot(d, top)) / radius;
		float seas = smoothstep(0.45, 0.62, textureLod(noise, m * 0.21 + vec2(0.13, 0.57), 0.0).r);
		float grain = textureLod(noise, m * 0.9 + vec2(0.7, 0.2), 0.0).r - 0.5;
		float limb = sqrt(max(1.0 - dot(m, m), 0.0));
		vec3 face = mix(vec3(0.93, 0.93, 0.88), vec3(0.45, 0.48, 0.55), seas * 0.8) + grain * 0.35;
		face *= 0.72 + 0.28 * limb;
		color = mix(color, face, smoothstep(1.02, 0.95, length(m)) * moon_up);
	}

	// a few drifting clouds
	if (cloud_amount > 0.0 && d.y > 0.0) {
		vec2 uv = d.xz / (d.y + 0.22) * 0.42 + vec2(TIME * 0.0016, TIME * 0.0007);
		float density = cloud_density(uv);
		float cover = smoothstep(0.60, 0.80, density) * smoothstep(0.02, 0.16, d.y) * cloud_amount;
		if (cover > 0.001) {
			vec2 toward = normalize(sun_dir.xz + vec2(0.001)) * 0.028;
			float thick = clamp((cloud_density(uv + toward) - 0.58) * 3.2, 0.0, 1.0);
			vec3 body = mix(cloud_light.rgb, cloud_shade.rgb, thick * 0.85);
			body += sun_color * pow(toward_sun, 8.0) * (1.0 - thick) * 0.35 * sun_up;
			color = mix(color, body, cover * 0.94);
		}
	}

	// under a rain cloud
	if (overcast > 0.0) {
		float heavy = texture(noise, d.xz / (up + 0.3) * 0.5 + vec2(TIME * 0.004, 0.0)).r;
		color = mix(color, overcast_color.rgb * (0.75 + 0.5 * heavy), 0.92 * overcast);
	}

	color = mix(color, horizon.rgb * mix(1.0, 0.6, smoothstep(0.0, -0.4, d.y)), smoothstep(0.0, -0.03, d.y));
	// a little even, patternless noise hides 8-bit color steps in smooth glows
	float grain = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453)
		+ fract(sin(dot(FRAGCOORD.xy, vec2(39.3468, 11.135))) * 24634.6345) - 1.0;
	color += grain / 255.0;
	ALBEDO = color;
}
"""
