extends SceneTree
## A trial of the "3D pixel" look for the figures (the user, 2026-12-03): Fumi modelled in Blender by
## tools/blender/fumi_model.py (after her concept picture build/concepts/villagers/fumi.png), loaded from
## its .glb here, lit in two flat tones with a warm shade, a one-pixel ink outline round the figure,
## rendered at the sprite's 96 x 128 through the game's camera angle. Nothing in the game uses it yet.
## Build the model first (headless Blender), then run with a window (hidden):
##   bash tools/hidden_run.sh --path . --script res://tools/chibi3d_preview.gd -- --glb=build/fumi3d/fumi.glb --out=shots/chibi3d
## Writes <out>/<way>_<pose>.png (way: down, right, left, up, and front only to compare with the concept;
## pose: idle, walk0-3; --ortho=N for another scale, --aim=N to move it up or down), and <out>/<way>_<pose>_grass.png on grass with its shadow.
## --pose=bathe writes only <out>/<way>_bathe.png: sat in the bath (the head and bare shoulders over the water).

const W := 96
const H := 128
const ORTHO_DEFAULT := 2.75         # world units from the bottom to the top of the picture
const PITCH := 30.0                 # data/camera.json lens "medium"
const YAW := 45.0
const WAYS := {"down": 18.0, "right": 72.0, "left": -108.0, "up": 198.0, "front": 45.0}
# 0 faces +z, the screen's lower left; 45 faces the camera. Each way is turned 18 degrees toward the
# camera (down, right) or away from it (left, up), so the front shows both eyes as the sprites do.
const INK := Color8(48, 26, 32)

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec4 base : source_color = vec4(1.0);
uniform sampler2D tex : source_color, filter_nearest, repeat_enable, hint_default_white;
uniform vec3 to_light = vec3(0.0, 1.0, 0.0);
uniform vec3 shade = vec3(0.80, 0.68, 0.84);
uniform float clip_y = -100.0;      // nothing drawn below this world height (the bathe pose's body)
uniform float whiten = 0.0;
uniform float soft = 0.0;
uniform vec4 soft_key : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec3 soft_centre = vec3(0.0, 1.8, 0.0);
uniform vec3 soft_radii = vec3(0.6, 0.6, 0.6);
uniform vec4 whiten_to : source_color = vec4(0.973, 0.757, 0.631, 1.0);
uniform vec4 feet_key : source_color = vec4(0.0, 0.0, 0.0, 0.0);   // --feet-white: this colour on a foot
uniform vec4 feet_to : source_color = vec4(0.96, 0.95, 0.95, 1.0);  // is painted as the tabi's white
uniform float tabi_top = 100.0;    // on the body: the feet's paints only below this (the hem's foot)
uniform vec4 foot_box = vec4(0.0);   // --thong: this foot's x min, x max, z min, z max (its own mesh)
uniform vec3 thong = vec3(0.0);       // --thong=to,from,lift: the straps drawn as a band (0: none)
uniform float thong_dir = 1.0;        // which way along z the toes point
varying vec3 lp;
uniform float thong_pink = 0.0;
// --sandal=toe_from,toe_top,strap_from,strap_to (with --sole): a foot drawn in flat parts by its shape, not
// the scan's paint (Haru's: the user, her feet a mess): the sole below sole_y, the bare toes at the front
// (u from toe_from, up to toe_top over the sole), the strap across them (u strap_from..strap_to), the
// rest the sock's white
uniform vec4 sandal = vec4(0.0);
uniform vec3 sandal_v = vec3(0.0);   // --sandal-v=post,side,width: the strap a V as the design's (the user)
uniform float sandal_body = 0.0;
uniform float hem_blue = 0.0;   // --hem-blue: with --feet-model, the body's blue below tabi_top kept as the hem (Shino's navy; Haru's green always)
// --body-warm=lo,hi,r,g,b: on the body between those heights, warm texels (red over blue) in the kimono's
// colour (Shino's: the scan's skin-brown under the sleeves showed by her hand as the arm swung)
uniform vec2 warm_band = vec2(-1.0);
// --hands-flat=skin r,g,b,dye r,g,b (stored sRGB): on the arms, the hand's skin one colour and the dyed
// fingertips another (Shino's: the scan's hands were blotched with the indigo, the user: a mess)
uniform float hands_flat = 0.0;
// --sleeve-flat=r,g,b: on the arms, the light grey-blue texels (well bluer than the navy and the hair's
// sheen) the cloth's navy: the scan's lighter seams on Mio's sleeves ran down them as a dotted line of
// specks (the user)
uniform float sleeve_flat = 0.0;
// --sleeve-inside=r,g,b,sat: on the arms, the greyish texels (their colour's spread under sat of its
// brightest, not dark) that colour: the inside of Mio's tl4 sleeve, grey with skin showing through, showed
// as a pale patch at the opening when her arm came up to the pole (2026-12-11)
uniform vec4 sleeve_inside = vec4(0.0, 0.0, 0.0, -1.0);
uniform vec4 sleeve_col : source_color = vec4(0.0, 0.05, 0.12, 1.0);
// with a fourth number, on the body above that height the same: the body's own bits of the sleeves at
// their edges carried them too
uniform float sleeve_body = 100.0;
uniform float sleeve_rmin = 0.012;
uniform float sleeve_db = 0.06;
uniform vec2 sleeve_keep = vec2(0.0, 0.03);   // --sleeve-keep=k,ref (the loose arm only)      // --sleeve-db: how much bluer than red a texel is to be cloth   // --sleeve-rmin: the flat navy only over texels redder than this
// --obi-wrap=lo,hi,r,g,b[,clo,chi,cr,cg,cb[,half]]: on the body between those heights the obi painted all the way
// round, a flat ring, so it curves round her as the camera looks down (the user: Shino's obi from behind
// a flat strip, not wrapped round her: the scan painted it on her front only); the cord a ring in it
uniform vec4 obi_band = vec4(-1.0);
uniform vec3 obi_col = vec3(0.15, 0.45, 0.78);
uniform vec3 cord_col = vec3(0.3, 0.29, 0.31);
uniform float obi_half = 100.0;   // the ring only this far either side of the middle (not the sleeves' insides the body kept)
uniform vec4 hand_skin : source_color = vec4(0.96, 0.78, 0.7, 1.0);
uniform vec4 hand_dye : source_color = vec4(0.16, 0.27, 0.78, 1.0);
uniform vec4 warm_to : source_color = vec4(0.0, 0.0, 0.0, 1.0);
// --knot=lo,hi,r,g,b: a second band like --body-warm, its warm texels the kimono's colour: the brown cord
// loop the image-to-3D model put on Shino's back above the obi (the user: take it off), painted out on the
// model so the cloth keeps its light and shade
uniform vec2 knot_band = vec2(-1.0);
// --patch=xlo,xhi,ylo,yhi,zlo,zhi,r,g,b,lum: in that box of the body's own space, texels darker than lum
// (linear) painted that colour: the dark shadow the model painted under Shino's cord loop, left on the
// cloth once the loop was cut off the mesh (scan.py CUT); a key colour (magenta) there is filled from the
// cloth round it in the pixel picture (villager3d_px.py --fill-key), so it keeps the cloth's shading
uniform vec3 patch_lo = vec3(1.0);
uniform vec3 patch_hi = vec3(-1.0);
uniform vec4 patch_to : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float patch_lum = 0.0;
uniform vec4 knot_to : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec3 foot_mark = vec3(-1.0);   // --foot-marks: each foot one flat colour (masks for drawing the feet by hand)   // on the body: its bits of the feet below tabi_top (not the hem's green) the sock
uniform vec4 toe_col : source_color = vec4(0.96, 0.75, 0.66, 1.0);
uniform vec4 strap_col : source_color = vec4(0.72, 0.53, 0.3, 1.0);
uniform vec4 sock_col : source_color = vec4(0.93, 0.91, 0.9, 1.0);
uniform vec3 thong_col = vec3(0.85, 0.11, 0.16);
uniform float hem_inside = -1.0;   // --hem-inside=h: the body's near-black texels below h in the hem's shade
uniform float sole_y = -1.0;        // --sole: a foot below this height is the sandal's sole, in its colour
uniform vec4 sole_col : source_color = vec4(0.33, 0.2, 0.18, 1.0);
varying float ly;
uniform float hand_drop = 0.0;      // --hand-drop=d: an arm part's skin (the hand) moved down d
uniform float gait_on = 0.0;        // --gait: the body's own mesh bent with the step (the head never)
uniform float gait = 0.0;           // the step's phase, 0..TAU over the four walk frames
uniform vec4 gait_y = vec4(0.15, 0.95, 1.12, 1.24);  // heights: the hem's foot, the hip, the chest, the neck
uniform float gait_side = 0.22;     // --gait-side=d: the hem moves fully with its leg beyond d from the middle
uniform vec3 gait_amp = vec3(0.0);  // the hem's swing with the legs, (the sway: _pose), the long hair's lag
// --hair-back=z: the hair's lag only behind this (the body's own z, +z her front): Mio's mustard obi's
// darker texels passed for hair and slid sideways in the step, dark smears on it (the user)
uniform float hair_back = 99.0;
varying vec3 wn;
varying vec3 wp;
void vertex() {
	ly = VERTEX.y;
	lp = VERTEX;
	if (hand_drop > 0.0) {
		// the hand (skin on an arm part) let down out of the wide sleeve: from above, at the sleeve's
		// edge, it read as an arm cut off (the user, Mio)
		vec3 hc = textureLod(tex, UV, 0.0).rgb;
		if (hc.r > 0.55 && hc.r > hc.b + 0.2) {
			VERTEX.y -= hand_drop;
		}
	}
	if (gait_on > 0.0) {
		vec3 v = VERTEX;
		// the hem over each leg goes forward and back with it (the +x foot steps forward by sin)
		float side = clamp(v.x / gait_side, -1.0, 1.0);
		float hem = 1.0 - smoothstep(gait_y.x, gait_y.y, v.y);
		v.z += gait_amp.x * sin(gait) * side * hem;
		// long dark hair below the neck swings a little after the body (not the navy obi: red not under blue)
		vec3 c = textureLod(tex, UV, 0.0).rgb;
		if (max(c.r, max(c.g, c.b)) < 0.33 && c.r >= c.b && c.g <= c.r + 0.04 && v.z < hair_back) {   // not a dark green (Haru's kimono)
			float hang = smoothstep(gait_y.w, gait_y.z, v.y);
			v.x -= gait_amp.z * cos(gait - 1.1) * hang;
		}
		VERTEX = v;
	}
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	if (wp.y < clip_y) {
		discard;
	}
	vec3 c = base.rgb * texture(tex, UV).rgb;
	// a foot the scan painted in the kimono's pattern (Sayo's): its tabi white, as the design's
	// over the sole: deep reds are the thong, in the design's red; the rest of the pinks the tabi's white
	// (in linear colour: the thong is the design's (237, 94, 111); the scan's near-black there, the thong's
	// shadow, read as a dark stripe across the foot when it stepped out, the user: the tabi in shade)
	if (hands_flat > 0.0) {
		if (c.r > 0.3 && c.r > c.b) {
			c = hand_skin.rgb;
		} else if (c.b > 0.25 && c.b > c.r * 2.0) {
			c = hand_dye.rgb;
		}
	}
	if (sleeve_inside.a > 0.0 && sleeve_flat > 0.0) {
		float mx = max(c.r, max(c.g, c.b));
		if (mx > 0.15 && (mx - min(c.r, min(c.g, c.b))) < sleeve_inside.a * mx) {
			c = sleeve_inside.rgb;
		}
	}
	if ((sleeve_flat > 0.0 || ly > sleeve_body) && c.b > c.r + sleeve_db && c.r > sleeve_rmin) {
		// sleeve_keep.x > 0: the scan's own light and dark kept on the flat navy, its folds (the texel's
		// brightness over sleeve_keep.y, the cloth's usual brightness, clamped to 0.5-1.6)
		float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
		c = sleeve_col.rgb * mix(1.0, clamp(lum / max(sleeve_keep.y, 1e-4), 0.5, 1.6), sleeve_keep.x);
	}
	if (ly > warm_band.x && ly < warm_band.y && c.r > c.b + 0.02) {
		c = warm_to.rgb;
	}
	if (all(greaterThan(lp, patch_lo)) && all(lessThan(lp, patch_hi))
			&& dot(c, vec3(0.3, 0.5, 0.2)) < patch_lum) {
		c = patch_to.rgb;
	}
	if (ly > knot_band.x && ly < knot_band.y && c.r > c.b + 0.02) {
		c = knot_to.rgb;
	}
	if (obi_band.y > obi_band.x && ly > obi_band.x && ly < obi_band.y && abs(lp.x) < obi_half) {
		c = (ly > obi_band.z && ly < obi_band.w) ? cord_col : obi_col;
	}
	if (sandal_body > 0.0 && ly < tabi_top && !(c.g > c.r * 1.15 && c.g > c.b * 1.15)
			&& !(hem_blue > 0.0 && c.b > c.r * 1.3 && c.b >= c.g)) {
		// the scan's bits of the feet left on the body: specks of sock over the toes, so left out
		discard;
	} else if (sandal.y > 0.0 && foot_box.y > foot_box.x) {
		float u = (lp.z - foot_box.z) / (foot_box.w - foot_box.z);
		u = thong_dir > 0.0 ? u : 1.0 - u;                       // 0 the heel, 1 the toe
		c = sock_col.rgb;
		if (sandal_v.z > 0.0) {
			// --sandal-v: the toe post at the foot's front middle (post of its length), the two straps
			// back from it to the foot's sides (side of its length); the toes ahead of the V, low, are
			// bare; the strap over them and the sock behind
			float v = (lp.x - foot_box.x) / (foot_box.y - foot_box.x);
			float line = sandal_v.x - (sandal_v.x - sandal_v.y) * min(abs(v - 0.5) * 2.0, 1.0);
			if (abs(u - line) < sandal_v.z && ly > sole_y) {
				c = strap_col.rgb;
			} else if (u > line && ly < sole_y + sandal.y) {
				c = toe_col.rgb;
			}
		} else if (u >= sandal.x && ly < sole_y + sandal.y) {
			c = (u >= sandal.z && u <= sandal.w) ? strap_col.rgb : toe_col.rgb;
		}
	} else if (thong.x > 0.0 && feet_key.a > 0.0 && ly < tabi_top) {
		// --thong: the scan's thong was scattered red dots (bright red they read as a mess, the user):
		// the whole foot the tabi's white, and the straps drawn on it, the same place in every frame
		c = feet_to.rgb;
		if (foot_box.y > foot_box.x) {
			float u = (lp.z - foot_box.z) / (foot_box.w - foot_box.z);
			u = thong_dir > 0.0 ? u : 1.0 - u;                       // 0 the heel, 1 the toe
			// the straps as the design's front view shows them: a band arching over the top of the foot
			// between thong.y and thong.x of its length, above thong.z over the sole (a V drawn by its
			// lines was lost under the hem: only the toes show)
			if (u >= thong.y && u <= thong.x && ly > sole_y + thong.z) {
				c = vec3(0.85, 0.11, 0.16);
			}
		}
	} else if (feet_key.a > 0.0 && ly < tabi_top) {
		// thong_col: the deep reds' colour, linear; --thong-pink keeps the light pink they had first
		// (vec3(0.9, 0.33, 0.4) taken as linear), which the user chose back over the design's red
		if (max(c.r, max(c.g, c.b)) < 0.08) {
			c = thong_pink > 0.0 ? thong_col : feet_to.rgb * 0.72;   // the dark stripe: pink, or the tabi in shade
		} else if (c.r - c.g > 0.1) {
			c = c.r - c.g > 0.42 ? thong_col : feet_to.rgb;
		}
	}
	// the kimono's dark inside, seen through the gap over a foot stepping out (a dark stripe across
	// Sayo's foot, the user): in a shade of the hem's own colour
	if (ly < hem_inside && max(c.r, max(c.g, c.b)) < 0.03) {   // linear: near-black only
		c = feet_key.rgb * 0.62;
	}
	// the sandal's sole all round in its brown (the scan painted its edge in the kimono's pink, Sayo's)
	if (ly < min(sole_y, tabi_top)) {
		c = sole_col.rgb;
	}
	// the bathe pose from a scanned towel body: the towel's white painted as skin (it is on her head)
	if (whiten > 0.0 && max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b)) < 0.12 && c.g > 0.45) {
		c = whiten_to.rgb;
	}
	// a scan's shell may have faces wound either way: drawn from both sides, lit by the side seen
	float d = dot(normalize(wn), to_light) * (FRONT_FACING ? 1.0 : -1.0);
	ALBEDO = d > 0.0 ? c : c * shade;
	// --sandal: the painted feet in one light, the scan's lumpy faces left two-tone specks on them
	if (sandal.y > 0.0 && foot_box.y > foot_box.x) {
		ALBEDO = c;
	}
	if (foot_mark.r >= 0.0) {
		ALBEDO = foot_mark;
	}
	// --soft-key: texels of one colour (a scan's evened hair) lit as a smooth round head, the normal
	// taken from the head's middle out to the point (soft_centre, soft_radii), shaded gradually: by
	// the scan's own lumpy normals the hard edge left patches of shade on Sayo's hair, one in the dent
	// her flower sits in (the user: blotches), and smoothing them did not span it
	if (soft > 0.0 && length(c - soft_key.rgb) < 0.45 * length(soft_key.rgb)) {
		vec3 n = normalize((wp - soft_centre) / (soft_radii * soft_radii));
		ALBEDO = mix(c * shade, c, smoothstep(-soft, soft, dot(n, to_light)));
	}
}
"""

# the bathe pose's bare shoulders, shaded like the model's painted face (its tones read off her front
# idle picture): a lit core, soft toward a warm shade on the side away from the light, pinker toward
# the edges, and the chin's shadow on the top under the head (in the shoulders' own space, a 1-across
# sphere)
const SKIN_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back;
uniform vec4 lit : source_color = vec4(0.988, 0.835, 0.706, 1.0);
uniform vec4 mid : source_color = vec4(0.973, 0.769, 0.631, 1.0);
uniform vec4 dark : source_color = vec4(0.933, 0.667, 0.557, 1.0);
uniform vec4 rim : source_color = vec4(0.835, 0.588, 0.529, 1.0);
uniform vec4 neck : source_color = vec4(0.957, 0.761, 0.651, 1.0);
uniform float rim_amount = 0.8;     // the pink toward the edges (none on the chest: it drew rings round it)
uniform float neck_amount = 0.5;    // the chin's shadow (the user: the neck too dark at 0.85 of a deeper tone)
uniform vec3 to_light = vec3(0.0, 1.0, 0.0);
uniform float soften = 0.0;         // the normal bent this far toward up, the rim faded as much: a part lit
                                    // like the shoulders' top beside it, with no seam where it meets them
varying vec3 wn;
varying vec3 lp;
void vertex() {
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	lp = VERTEX;
}
void fragment() {
	float d = dot(normalize(mix(normalize(wn), vec3(0.0, 1.0, 0.0), soften)), to_light) * 0.5 + 0.5;
	vec3 c = mix(dark.rgb, mid.rgb, smoothstep(0.25, 0.55, d));
	c = mix(c, lit.rgb, smoothstep(0.55, 0.85, d));
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	c = mix(c, rim.rgb, smoothstep(0.45, 0.95, edge) * rim_amount * (1.0 - soften));
	// under the chin: the top of the shoulders in the middle, where the neck meets them
	float under = smoothstep(0.30, 0.42, lp.y) * (1.0 - smoothstep(0.16, 0.30, abs(lp.x)));
	c = mix(c, neck.rgb, under * neck_amount);
	ALBEDO = c;
}
"""

# an ink shell (a material named ink...): only its far side, in the ink colour
const INK_SHADER := """
shader_type spatial;
render_mode unshaded, cull_front;
uniform float clip_y = -100.0;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	if (wp.y < clip_y) {
		discard;
	}
	ALBEDO = vec3(%f, %f, %f);
}
"""

var ORTHO := ORTHO_DEFAULT          # --ortho=N: a smaller one draws the figure larger
var aim := 1.28                     # --aim=N: the height the camera looks at (higher: the figure lower)
var bathe := false                  # --pose=bathe: sat in a bath, the head and bare shoulders over the water
var soft_key := Color.BLACK
var soft := 0.0
var soft_head := Vector4(1.8, 0.6, 0.6, 0.6)
var soft_mats := []
# --gait=hem,sway,hair,step,lift,arm: a softer walk (the user: Sayo's walk looked odd, 2026-12-07): the
# hem swinging with the legs, the hips swaying, long hair after them, longer and higher steps, a smaller
# arm swing. Without it the old walk (Fumi's, Haru's pictures): steps 0.09 / 0.04, arms 18 degrees.
var gait_amp := Vector3.ZERO
var gait_step := 0.09
# --gait-side=d: how far out from the middle a trouser leg moves fully with its foot (0.22: Mio's legs moved
# only a fifth of her feet's step, so her shins came out of the cuffs' edges, the user)
var gait_side := 0.22
var gait_lift := 0.04
var gait_arm := 18.0
# --arm-back=f: the arm's swing back only f of its swing forward. The camera looks down at her turned
# figure: an arm swung back went away from it, behind her body, and its hand read as a stub (the user:
# Mio's right arm shorter than her left in walk 2 and 3), its top turning forward through her obi
var arm_back := 1.0
var hair_back := 99.0
var sleeve_db := 0.06
var sleeve_keep := Vector2(0.0, 0.03)
var sleeve_loose := ""   # --sleeve-loose=arm_R: --sleeve-rmin / --sleeve-db on that arm only (arm_L holds hair strands)
var sleeve_rmin := 0.012   # --sleeve-rmin=r (Mio's pole arm from another scan: its navy darker in red)
var sleeve_inside := Vector4(0.0, 0.0, 0.0, -1.0)   # --sleeve-inside=r,g,b,sat
var sleeve_flat := []   # --sleeve-flat=r,g,b[,body above] (0..1, sRGB)
var gait_y := Vector4(0.15, 0.95, 1.12, 1.24)
var body_mats := []
var feet_key := Color(0, 0, 0, 0)
var cam_right := Vector3.RIGHT
var walk_frames := 4     # --frames=8: eight walk pictures a cycle (the user: four looked jerky, Sayo)
var sole := Vector4(-1, 0, 0, 0)
var tabi_top := 100.0
var hem_inside := -1.0
var thong_v := Vector3.ZERO
var sandal_v := Vector3.ZERO   # --sandal-v=post,side,width
var hands_flat := []   # --hands-flat=r,g,b,r,g,b: skin, dye
var body_warm := []   # --body-warm=lo,hi,r,g,b
var knot := []        # --knot=lo,hi,r,g,b
var patch := []       # --patch=xlo,xhi,ylo,yhi,zlo,zhi,r,g,b,lum
var obi_wrap := []    # --obi-wrap=lo,hi,r,g,b[,clo,chi,cr,cg,cb[,half]]
var feet_model := false   # --feet-model: the scan's feet replaced by modelled sock, toes, V strap and sole
var foot_marks := false   # --foot-marks: leg_L red, leg_R blue, flat
var sandal := Vector4.ZERO   # --sandal=toe_from,toe_top,strap_from,strap_to
var thong_pink := false   # --thong-pink: the feet's reds and their near-black the first light pink
var thong_dir := 1.0
var body_clip := 0.0     # --body-clip=h: nothing of the body (not the feet) drawn below h
var bathe_scan := false
var bathe_scan_scale := 1.0
# --pose=act: the action poses a villager's day plan uses (Villagers.pose), two frames each: fish0 / fish1
# (a rod held out over the water, its tip up, then dipped), work0 / work1 (mending a net held in both
# hands, the needle hand up, then pulled down; Mio's work), pole0 / pole1 (the ferry pole held upright at
# her side, the hands high, then pushed down). Mio's 3D model had none (the user, 2026-12-10).
var act := false
# --arm-stretch=d,y[,band]: each arm's mesh below height y (in the arm's space, from the shoulder's pivot,
# down negative) moved down by d, eased in over band above it: the bare forearm between the sleeve and the
# hand made longer, the sleeve and the hand as they were (Mio's hands ended at her hips, 8 rows above the
# other villagers': the user, 2026-12-10)
var arm_stretch := Vector3.ZERO
var props := {}                     # pose name -> the Node3D holding that pose's held thing
var hand_local := []                # each arm's hand (the lowest point of its mesh) in the arm's space
var fish_grip := Vector3(-0.10, -0.35, 0.45)   # --fish-grip=x,y,z
# --fish-hands=fl0,tl0,fr0,tr0,fl1,tl1,fr1,tr1: the arms posed by these angles (forward raise, turn in; arm_L
# then arm_R, fish0 then fish1) and the rod laid through both fists, from the left one out past the right
# (Mio's tl4 model, 2026-12-11: her short arms could not both reach a rod laid on a set line, one hand was
# left open on her belly)
var fish_hands: Array[float] = []
# --fish-model=gx,gy,gz,dx,dy,dz,dip: both arms as the model holds them (Mio's arms from a fishing pose model,
# arm_swap.py, 2026-12-12), not turned; the rod through the fists' middle g (the figure's space) along d, its
# rise d.y lowered to dip in fish1
var fish_model: Array[float] = []
# --act-still: in the action poses no arm is turned at all (a model made in the pose: Mio's fishing and pole
# models, 2026-12-12, her head grafted on at the neck; a turned part of a posed body tore it)
var act_still := false
var pole_lean := Vector2.ZERO   # --pole-lean=x,z: in pole1 the pole through the fist leans this way (the push, with --act-still)
var pole_lean0 := Vector2.ZERO  # --pole-lean0=x,z: the same in pole0 (Mio's pole leant out clear of her big head, 2026-12-12)
# --fish-arm=f0,t0,y0,f1,t1,y1: in the fish poses arm_R (a modelled arm held out with a closed fist, the pole
# model's: arm_swap.py) turned like --pole-arm, the rod through --pole-fist out ahead and to her right, tip up
# (fish0) or dipped (fish1); the left arm hanging (Mio, 2026-12-12: one hand on the rod, the user: the two-hand
# grip at her waist read wrong)
var fish_arm: Array[float] = []
var fish_dir: Array[float] = [-0.35, 0.75, 1.0]   # --fish-dir=x,y,z: the rod's way with --fish-arm (fish1's rise --fish-dip)
var fish_butt := 0.08
# --pole-hands=f0,t0,f1,t1,lx,lz: the pole through the right fist (arm_R raised f, turned in t; pole0, pole1),
# leaning lx to her right and lz forward per unit up, the left arm searched so its fist meets it above the right
# one (Mio's tl4 model, 2026-12-11: her standing arm turned out to the side tore the sleeve at the shoulder)
var pole_hands: Array[float] = []   # --fish-butt=d: with --fish-hands, the rod on past the left fist by d
var fish_rod_away := 0.06   # --fish-rod-away=d
# --fish-dip=y: the rod's rise in the dipped frame (fish1), against 0.75 in fish0; lower than about 0.6
# the arms turned so far the hands no longer looked like fish0's (the user: fish1's like fish0's)
var fish_dip := 0.6
var work_arms: Array[float] = []     # --work-arms=f,t,f,t,f,t,f,t: arm_L and arm_R's forward raise and turn in, work0 then
									 # work1 (Mio's back pictures: at 50-62 forward from behind the sleeves read as lumps, the user)
var pole_arm: Array[float] = []      # --pole-arm=f0,t0,y0,f1,t1,y1: arm_R's forward raise, turn in and swing out, pole0 / pole1
var pole_fist := Vector3.ZERO        # --pole-fist=x,y,z: the fist in arm_R's own space (see _act)
var fist_local := []                # each arm's fist: the middle of its mesh's lowest 0.09, in the arm's space
const ACT_POSES: Array[String] = ["fish0", "fish1", "work0", "work1", "pole0", "pole1"]
var towel := false                  # --pose=towel: standing and walking wrapped in a bath towel (the sento's maps)
var towel_upper: Node3D             # the towel pose's body over the hips (bobs with the head)
var towel_arms := []                # its arms' pivots at the shoulders, its legs' at the hips
var towel_legs := []
var out := "shots/chibi3d"
var glb := "build/fumi3d/fumi.glb"
var sv: SubViewport
var fig: Node3D
var legs := []
var arms := []
var upper: Node3D
var chest_parts := []               # the bathe pose's chest: left out of the back views (from behind its
                                    # edge showed through the shoulders as a light line)
var ground: MeshInstance3D
var jobs := []
var wait := 0
var last: Image
var shader: Shader
var ink_shader: Shader
var to_light := Vector3.UP
var arms_in := 0.0
var ss := 1          # --ss=N: rendered N times larger, each N x N block's commonest colour kept


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--glb="):
			glb = a.substr(6)
		elif a.begins_with("--ortho="):
			ORTHO = a.substr(8).to_float()
		elif a.begins_with("--aim="):
			aim = a.substr(6).to_float()
		elif a.begins_with("--ss="):
			ss = maxi(1, a.substr(5).to_int())
		elif a.begins_with("--arms-in="):
			# --arms-in=deg: both arms turned in toward the body by that much at the shoulder, in every
			# pose (Sayo's held out too far, the user 2026-12-07)
			arms_in = a.substr(10).to_float()
		elif a.begins_with("--gait-side="):
			gait_side = a.substr(12).to_float()
		elif a.begins_with("--gait="):
			var g := a.substr(7).split(",")
			gait_amp = Vector3(g[0].to_float(), g[1].to_float(), g[2].to_float())
			gait_step = g[3].to_float()
			gait_lift = g[4].to_float()
			gait_arm = g[5].to_float()
		elif a.begins_with("--sleeve-flat="):
			sleeve_flat = Array(a.substr(14).split(",")).map(func(v): return float(v))
		elif a.begins_with("--hair-back="):
			hair_back = a.substr(12).to_float()
		elif a.begins_with("--work-arms="):
			for v in a.substr(12).split(","):
				work_arms.append(v.to_float())
		elif a.begins_with("--pole-arm="):
			for v in a.substr(11).split(","):
				pole_arm.append(v.to_float())
		elif a.begins_with("--pole-fist="):
			var g := a.substr(12).split(",")
			pole_fist = Vector3(g[0].to_float(), g[1].to_float(), g[2].to_float())
		elif a.begins_with("--pole-cap="):
			pole_cap = a.substr(11).to_float()
		elif a.begins_with("--sleeve-loose="):
			sleeve_loose = a.substr(15)
		elif a.begins_with("--sleeve-keep="):
			var g := a.substr(14).split(",")
			sleeve_keep = Vector2(g[0].to_float(), g[1].to_float())
		elif a.begins_with("--sleeve-db="):
			sleeve_db = a.substr(12).to_float()
		elif a.begins_with("--sleeve-rmin="):
			sleeve_rmin = a.substr(14).to_float()
		elif a.begins_with("--fish-dip="):
			fish_dip = a.substr(11).to_float()
		elif a.begins_with("--fish-rod-away="):
			fish_rod_away = a.substr(16).to_float()
		elif a.begins_with("--pole-hands="):
			for v in a.substr(13).split(","):
				pole_hands.append(v.to_float())
		elif a.begins_with("--fish-butt="):
			fish_butt = a.substr(12).to_float()
		elif a.begins_with("--fish-dir="):
			fish_dir.clear()
			for v in a.substr(11).split(","):
				fish_dir.append(v.to_float())
		elif a.begins_with("--fish-arm="):
			for v in a.substr(11).split(","):
				fish_arm.append(v.to_float())
		elif a.begins_with("--pole-lean0="):
			var pl0 := a.substr(13).split(",")
			pole_lean0 = Vector2(pl0[0].to_float(), pl0[1].to_float())
		elif a.begins_with("--pole-lean="):
			var pl := a.substr(12).split(",")
			pole_lean = Vector2(pl[0].to_float(), pl[1].to_float())
		elif a == "--act-still":
			act_still = true
		elif a.begins_with("--fish-model="):
			for v in a.substr(13).split(","):
				fish_model.append(v.to_float())
		elif a.begins_with("--fish-hands="):
			for v in a.substr(13).split(","):
				fish_hands.append(v.to_float())
		elif a.begins_with("--fish-grip="):
			var g := a.substr(12).split(",")
			fish_grip = Vector3(g[0].to_float(), g[1].to_float(), g[2].to_float())
		elif a.begins_with("--arm-back="):
			arm_back = a.substr(11).to_float()
		elif a.begins_with("--feet-white="):
			# --feet-white=r,g,b (stored sRGB): that colour on the feet (leg_L / leg_R) drawn as white tabi
			var k := a.substr(13).split(",")
			feet_key = Color(k[0].to_float(), k[1].to_float(), k[2].to_float(), 1.0)
		elif a == "--thong-pink":
			thong_pink = true
		elif a.begins_with("--thong="):
			# --thong=to,from,lift[,dir]: the strap band from `from` to `to` of the foot's length (heel 0,
			# toe 1), above `lift` over the sole; dir 1 or -1, the toes' way along z
			var k := a.substr(8).split(",")
			thong_v = Vector3(k[0].to_float(), k[1].to_float(), k[2].to_float())
			if k.size() > 3:
				thong_dir = k[3].to_float()
		elif a.begins_with("--hem-inside="):
			hem_inside = a.substr(13).to_float()
		elif a.begins_with("--body-clip="):
			body_clip = a.substr(12).to_float()
		elif a.begins_with("--tabi-top="):
			tabi_top = a.substr(11).to_float()
		elif a.begins_with("--frames="):
			walk_frames = a.substr(9).to_int()
		elif a.begins_with("--hands-flat="):
			hands_flat = Array(a.substr(13).split(",")).map(func(v): return float(v))
		elif a.begins_with("--obi-wrap="):
			obi_wrap = Array(a.substr(11).split(",")).map(func(v): return float(v))
		elif a.begins_with("--patch="):
			patch = Array(a.substr(8).split(",")).map(func(v): return float(v))
		elif a.begins_with("--knot="):
			knot = Array(a.substr(7).split(",")).map(func(v): return float(v))
		elif a.begins_with("--body-warm="):
			body_warm = Array(a.substr(12).split(",")).map(func(v): return float(v))
		elif a.begins_with("--foot-dims="):
			var fd := Array(a.substr(12).split(",")).map(func(v): return float(v))
			foot_dims = Vector3(fd[0], fd[1], fd[2] if fd.size() > 2 else 0.0)
		elif a.begins_with("--foot-at="):
			foot_at = Array(a.substr(10).split(",")).map(func(v): return float(v))
		elif a.begins_with("--hand-drop="):
			hand_drop = a.substr(12).to_float()
		elif a == "--no-strap-back":
			strap_back = false
		elif a.begins_with("--heel-w="):
			heel_w = a.substr(9).to_float()
		elif a.begins_with("--heel-h="):
			heel_h = a.substr(9).to_float()
		elif a.begins_with("--ankle-w="):
			ankle_w = a.substr(10).to_float()
		elif a == "--feet-even":
			feet_even = true
		elif a.begins_with("--foot-size="):
			foot_size = a.substr(12).to_float()
		elif a == "--feet-model":
			feet_model = true
		elif a.begins_with("--ankle="):
			ankle_top = a.substr(8).to_float()
		elif a == "--hem-blue":
			hem_blue = true
		elif a.begins_with("--feet-colours="):
			var fc := a.substr(15).split(",")
			FOOT_SOCK = Color.html(fc[0])
			FOOT_SKIN = Color.html(fc[1])
			FOOT_STRAP = Color.html(fc[2])
			FOOT_SOLE = Color.html(fc[3])
		elif a == "--foot-marks":
			foot_marks = true
		elif a.begins_with("--sandal-v="):
			var k := a.substr(11).split(",")
			sandal_v = Vector3(k[0].to_float(), k[1].to_float(), k[2].to_float())
		elif a.begins_with("--sandal="):
			var k := a.substr(9).split(",")
			sandal = Vector4(k[0].to_float(), k[1].to_float(), k[2].to_float(), k[3].to_float())
		elif a.begins_with("--sole="):
			# --sole=height,r,g,b (colour stored sRGB): the feet below that height drawn as the sole
			var k := a.substr(7).split(",")
			sole = Vector4(k[0].to_float(), k[1].to_float(), k[2].to_float(), k[3].to_float())
		elif a.begins_with("--gait-y="):
			var g := a.substr(9).split(",")
			gait_y = Vector4(g[0].to_float(), g[1].to_float(), g[2].to_float(), g[3].to_float())
		elif a == "--pose=bathe":
			bathe = true
		elif a == "--pose=towel":
			towel = true
		elif a.begins_with("--arm-stretch="):
			var k := a.substr(14).split(",")
			arm_stretch = Vector3(k[0].to_float(), k[1].to_float(), k[2].to_float() if k.size() > 2 else 0.04)
		elif a == "--pose=act":
			act = true
		elif a.begins_with("--sleeve-inside="):
			var si := a.substr(16).split(",")
			sleeve_inside = Vector4(si[0].to_float(), si[1].to_float(), si[2].to_float(), si[3].to_float())
		elif a.begins_with("--act-cap-colour="):
			var cc := a.substr(17).split(",")
			JACKET = Color8(cc[0].to_int(), cc[1].to_int(), cc[2].to_int())
		elif a.begins_with("--act-cap="):
			var k := a.substr(10).split(",")
			act_cap = Vector3(k[0].to_float(), k[1].to_float(), k[2].to_float())
		elif a.begins_with("--soft-key="):
			# --soft-key=r,g,b (stored sRGB, 0..1) and --soft=N: that colour's texels shaded gradually
			var k := a.substr(11).split(",")
			soft_key = Color(k[0].to_float(), k[1].to_float(), k[2].to_float())
		elif a.begins_with("--soft="):
			soft = a.substr(7).to_float()
		elif a.begins_with("--soft-head="):
			# --soft-head=y,rx,ry,rz: the round head the soft hair is lit as (its middle's height over
			# the feet, its radii)
			var h := a.substr(12).split(",")
			soft_head = Vector4(h[0].to_float(), h[1].to_float(), h[2].to_float(), h[3].to_float())
		elif a.begins_with("--bathe-body="):
			# --bathe-body=scan[:scale]: the bathe pose's shoulders from the model's own (towel) body,
			# scaled about the chin, in place of the added rounds (a comparison for the user, 2026-12-07)
			bathe_scan = true
			var parts := a.substr(13).split(":")
			if parts.size() > 1:
				bathe_scan_scale = parts[1].to_float()
	DirAccess.make_dir_recursive_absolute(_abs(out))
	shader = Shader.new()
	shader.code = SHADER
	ink_shader = Shader.new()
	var ink_lin := INK.srgb_to_linear()
	ink_shader.code = INK_SHADER % [ink_lin.r, ink_lin.g, ink_lin.b]
	sv = SubViewport.new()
	sv.size = Vector2i(W * ss, H * ss)
	sv.transparent_bg = true
	sv.own_world_3d = true
	sv.msaa_3d = Viewport.MSAA_DISABLED
	sv.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sv)
	_stage()
	fig = _load(_abs(glb))
	if fig == null:
		quit(1)
		return
	sv.add_child(fig)
	if arm_stretch.x != 0.0:
		_stretch_arms()
	if act:
		_act_props()
	for way in WAYS:
		if bathe:
			jobs.append([way, "bathe", false])
			continue
		if act:
			for pose in ACT_POSES:
				jobs.append([way, pose, false])
				jobs.append([way, pose, true])
			continue
		for pose in ["idle"] + range(walk_frames).map(func(k): return "walk%d" % k):
			jobs.append([way, pose, false])
			if not towel:
				jobs.append([way, pose, true])
	_next()


func _abs(p: String) -> String:
	return p if p.is_absolute_path() else ProjectSettings.globalize_path("res://" + p)


## The model from its .glb (read at run time, no import), every surface given the two-tone shader with
## its own colour and texture; the parts the walk moves found by name.
func _load(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		push_error("chibi3d_preview: cannot read %s" % path)
		return null
	var scene := doc.generate_scene(state) as Node3D
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if src != null and src.resource_name.begins_with("ink"):
				# an ink shell: a part's larger copy drawn only from its far side, a one-pixel line where
				# the part stands in front of another of the same colour (the bun on the head)
				var ink := ShaderMaterial.new()
				ink.shader = ink_shader
				mi.set_surface_override_material(s, ink)
				continue
			var m := ShaderMaterial.new()
			m.shader = shader
			m.set_shader_parameter("to_light", to_light)
			m.set_shader_parameter("soft", soft)
			m.set_shader_parameter("soft_key", soft_key)
			m.set_shader_parameter("soft_radii", Vector3(soft_head.y, soft_head.z, soft_head.w))
			soft_mats.append(m)
			var anc: Node = mi
			while anc != null and not String(anc.name) in ["leg_L", "leg_R"]:
				anc = anc.get_parent()
			if anc == null and mi.name == "body" and sole.x > 0.0:
				# the scan joined bits of the sandals and tabi to the hem's foot: painted as the feet
				m.set_shader_parameter("tabi_top", tabi_top)
				if hem_inside > 0.0:
					m.set_shader_parameter("hem_inside", hem_inside)
				if body_clip > 0.0:
					# the bits of the sandals the scan joined to the hem's foot left out: they stayed put
					# while the feet stepped, a brown patch between them (Sayo's, the user)
					m.set_shader_parameter("clip_y", body_clip)
				m.set_shader_parameter("feet_key", feet_key)
				if sandal != Vector4.ZERO or feet_model:
					m.set_shader_parameter("sandal_body", 1.0)
					if hem_blue:
						m.set_shader_parameter("hem_blue", 1.0)
				m.set_shader_parameter("sole_y", sole.x)
				m.set_shader_parameter("sole_col", Color(sole.y, sole.z, sole.w))
			if anc != null and feet_key.a > 0.0:
				m.set_shader_parameter("feet_key", feet_key)
				if thong_pink:
					m.set_shader_parameter("thong_pink", 1.0)
					m.set_shader_parameter("thong_col", Vector3(0.9, 0.33, 0.4))
				if thong_v != Vector3.ZERO:
					var box := mi.get_aabb()
					m.set_shader_parameter("foot_box", Vector4(box.position.x, box.end.x, box.position.z, box.end.z))
					m.set_shader_parameter("thong", thong_v)
					m.set_shader_parameter("thong_dir", thong_dir)
			if anc != null and foot_marks:
				m.set_shader_parameter("foot_mark", Vector3(1, 0, 0) if String(anc.name) == "leg_L" else Vector3(0, 0, 1))
			if anc != null and sandal != Vector4.ZERO:
				var fb := mi.get_aabb()
				m.set_shader_parameter("foot_box", Vector4(fb.position.x, fb.end.x, fb.position.z, fb.end.z))
				m.set_shader_parameter("sandal", sandal)
				m.set_shader_parameter("sandal_v", sandal_v)
				m.set_shader_parameter("thong_dir", thong_dir)
			if anc != null and sole.x > 0.0:
				m.set_shader_parameter("sole_y", sole.x)
				m.set_shader_parameter("sole_col", Color(sole.y, sole.z, sole.w))
			if hand_drop > 0.0:
				var ha: Node = mi
				while ha != null and not String(ha.name) in ["arm_L", "arm_R"]:
					ha = ha.get_parent()
				if ha != null:
					m.set_shader_parameter("hand_drop", hand_drop)
			if mi.name == "body" and sleeve_flat.size() == 4:
				m.set_shader_parameter("sleeve_body", sleeve_flat[3])
				m.set_shader_parameter("sleeve_col", Color(sleeve_flat[0], sleeve_flat[1], sleeve_flat[2]))
			if sleeve_flat.size() >= 3:
				var sl: Node = mi
				while sl != null and not String(sl.name) in ["arm_L", "arm_R"]:
					sl = sl.get_parent()
				if sl != null:
					m.set_shader_parameter("sleeve_flat", 1.0)
					m.set_shader_parameter("sleeve_inside", sleeve_inside)
					if sleeve_loose == "" or String(sl.name) == sleeve_loose:
						m.set_shader_parameter("sleeve_rmin", sleeve_rmin)
						m.set_shader_parameter("sleeve_db", sleeve_db)
						m.set_shader_parameter("sleeve_keep", sleeve_keep)
					m.set_shader_parameter("sleeve_col", Color(sleeve_flat[0], sleeve_flat[1], sleeve_flat[2]))
			if hands_flat.size() == 6:
				var arm_anc: Node = mi
				while arm_anc != null and not String(arm_anc.name) in ["arm_L", "arm_R"]:
					arm_anc = arm_anc.get_parent()
				if arm_anc != null:
					m.set_shader_parameter("hands_flat", 1.0)
					m.set_shader_parameter("hand_skin", Color(hands_flat[0], hands_flat[1], hands_flat[2]))
					m.set_shader_parameter("hand_dye", Color(hands_flat[3], hands_flat[4], hands_flat[5]))
			if mi.name == "body" and patch.size() == 10:
				m.set_shader_parameter("patch_lo", Vector3(patch[0], patch[2], patch[4]))
				m.set_shader_parameter("patch_hi", Vector3(patch[1], patch[3], patch[5]))
				m.set_shader_parameter("patch_to", Color(patch[6], patch[7], patch[8]))
				m.set_shader_parameter("patch_lum", patch[9])
			if mi.name == "body" and knot.size() == 5:
				m.set_shader_parameter("knot_band", Vector2(knot[0], knot[1]))
				m.set_shader_parameter("knot_to", Color(knot[2], knot[3], knot[4]))
			if mi.name == "body" and body_warm.size() == 5:
				m.set_shader_parameter("warm_band", Vector2(body_warm[0], body_warm[1]))
				m.set_shader_parameter("warm_to", Color(body_warm[2], body_warm[3], body_warm[4]))
			if mi.name == "body" and obi_wrap.size() >= 5:
				var cl: float = obi_wrap[5] if obi_wrap.size() >= 10 else -1.0
				var ch: float = obi_wrap[6] if obi_wrap.size() >= 10 else -1.0
				m.set_shader_parameter("obi_band", Vector4(obi_wrap[0], obi_wrap[1], cl, ch))
				m.set_shader_parameter("obi_col", Vector3(obi_wrap[2], obi_wrap[3], obi_wrap[4]))
				if obi_wrap.size() >= 10:
					m.set_shader_parameter("cord_col", Vector3(obi_wrap[7], obi_wrap[8], obi_wrap[9]))
				if obi_wrap.size() >= 11:
					m.set_shader_parameter("obi_half", obi_wrap[10])
			if mi.name == "body":
				body_mats.append(m)
				m.set_shader_parameter("gait_y", gait_y)
				m.set_shader_parameter("gait_amp", gait_amp)
				m.set_shader_parameter("gait_side", gait_side)
				m.set_shader_parameter("hair_back", hair_back)
			if src != null:
				m.set_shader_parameter("base", src.albedo_color)
				if src.albedo_texture != null:
					m.set_shader_parameter("tex", src.albedo_texture)
			mi.set_surface_override_material(s, m)
	for n in ["leg_L", "leg_R"]:
		legs.append(scene.find_child(n, true, false))
	for n in ["arm_L", "arm_R"]:
		arms.append(scene.find_child(n, true, false))
	upper = scene.find_child("upper", true, false)
	if legs.has(null) or arms.has(null) or upper == null:
		push_error("chibi3d_preview: the model lacks leg_L / leg_R / arm_L / arm_R / upper")
		return null
	# turned about the middle of its feet, so the feet stand on the same spot in every way it faces
	var feet := AABB()
	var first := true
	for leg: Node3D in legs:
		for mi: MeshInstance3D in [leg] + leg.find_children("*", "MeshInstance3D", true, false) if leg is MeshInstance3D else leg.find_children("*", "MeshInstance3D", true, false):
			var box := _box_in(mi, scene)
			feet = box if first else feet.merge(box)
			first = false
	if not first:
		scene.position = Vector3(-feet.get_center().x, 0.0, -feet.get_center().z)
	# after the turn's centre is taken from the scan's feet, so the figure stands where it did
	if feet_model:
		# --feet-even: both feet built on the smaller of the two scan feet's width and length, each on its
		# own middle (Mio's scan: her left foot's box near a third bigger, the user: one foot a monster's)
		var even := Vector2.ZERO
		if feet_even:
			for leg: Node3D in legs:
				var b := _foot_box(leg)
				even = Vector2(b.size.x, b.size.z) if even == Vector2.ZERO else Vector2(minf(even.x, b.size.x), minf(even.y, b.size.z))
		for leg: Node3D in legs:
			_model_foot(leg, even)
	var holder := Node3D.new()
	holder.add_child(scene)
	if bathe:
		_bath_parts(scene, holder)
	elif towel:
		_towel_parts(scene, holder)
	return holder


## --feet-model: a foot made of simple shapes in place of the scan's (Haru's: the scan's feet were lumps
## painted in patches, the user: a mess; drawn over in 2D they no longer turned with her, the user): an
## oval sole, the sock over the heel and the ankle, the bare toes at the front, a V strap from the toe post
## back to the sole's sides, as her design. Built in the leg's own space on the scan foot's box, so it
## steps with the leg and turns with the figure. The toes point +z (the figure's front).
# Haru's: tabi white, a light strap. --feet-colours=sock,toes,strap,sole (hex) for another design (Shino's:
# bare feet, the sock in skin, a dark brown strap like her sole)
var FOOT_SOCK := Color8(238, 235, 232)
var FOOT_SKIN := Color8(246, 196, 170)
var FOOT_STRAP := Color8(196, 146, 84)
var FOOT_SOLE := Color8(104, 66, 46)
var hem_blue := false
# --foot-dims=w,l[,dz]: the modelled foot's width and length in model units (and its middle moved dz
# forward), not the scan foot's box (Mio's grafted body: her feet cut off at the cuff, the box held the
# whole shin and the feet and ankles came out lumps three times too thick, the user: the legs a mess);
# --ankle-w=d: the ankle's thickness, not two thirds of the foot's width
var foot_dims := Vector3.ZERO
var ankle_w := 0.0
# --foot-at=x+,z+,x-,z-: the ankles' middles (model x and z) for the leg on +x and on -x: under the middle
# of the trouser hems (Mio's scan boxes were lopsided, 0.11 and -0.17, so her shins came out at the cuffs'
# edges, the user); measured off the mesh's hem ring
var foot_at: Array = []
# --heel-h=h: the heel and instep's dome height (0.24: from behind and above it filled the rows under the
# cuff, so Mio's ankle read as wide as her heel; lower, the narrow ankle shows between them)
var heel_h := 0.24
# --no-strap-back: the sandals' straps left out of the back pictures (from behind and above the strap's
# toe end shows higher than the heel, past a narrow ankle, as a brown stick between the legs: the user)
var strap_back := true
var hand_drop := 0.0
var strap_parts: Array[Node3D] = []
# --heel-w=d: the heel dome's width (a heel is about as wide as the ankle, not most of the foot's width)
var heel_w := 0.0
var feet_even := false   # --feet-even: both modelled feet the smaller scan foot's size
var foot_size := 1.0   # --foot-size=s: the modelled foot's width and length times s about its middle (Mio's: the scan's foot box made hers bigger than Shino's, the user)
var ankle_top := 0.36   # --ankle=h: the ankle's top (Haru's 0.36 under her hem; Shino's hem is shorter: it showed through as she stepped)


func _foot_box(leg: Node3D) -> AABB:
	var mi := leg as MeshInstance3D
	return mi.get_aabb() if mi != null and mi.mesh != null else AABB(Vector3(-0.13, 0, -0.18), Vector3(0.26, 0.27, 0.37))


func _model_foot(leg: Node3D, even := Vector2.ZERO) -> void:
	var mi := leg as MeshInstance3D
	var box: AABB = _foot_box(leg)
	print("foot box ", leg.name, " ", box.size)
	if even != Vector2.ZERO:
		box = AABB(box.get_center() - Vector3(even.x, box.size.y, even.y) * 0.5, Vector3(even.x, box.size.y, even.y))
	for c: MeshInstance3D in leg.find_children("*", "MeshInstance3D", true, false):
		c.visible = false
	if mi != null:
		mi.mesh = null
	var w := box.size.x * foot_size
	var l := box.size.z * foot_size
	var cx := box.get_center().x
	var cz := box.get_center().z
	if foot_dims != Vector3.ZERO:
		w = foot_dims.x
		l = foot_dims.y
		cz += foot_dims.z
	if foot_at.size() == 4:
		# the ankle (cz - l * 0.12) set at the hem's middle on this side
		var i := 0 if cx > 0.0 else 2
		cx = foot_at[i]
		cz = foot_at[i + 1] + l * 0.12
	print("foot at ", leg.name, " ", Vector2(cx, cz))
	var sole_h := 0.045
	# the sole: a flat oval, the full foot's length
	_foot_part(leg, _cyl(0.5, 0.5, 1.0), Vector3(cx, sole_h * 0.5, cz), Vector3(w * 0.92, sole_h, l * 0.98), FOOT_SOLE)
	# the bare toes: a low half-dome at the front, on the sole
	_foot_part(leg, _sphere(true), Vector3(cx, sole_h, cz + l * 0.24), Vector3(w * 0.74, 0.12, l * 0.44), FOOT_SKIN)
	# the sock: the heel and instep a half-dome, then the ankle up under the hem
	_foot_part(leg, _sphere(true), Vector3(cx, sole_h, cz - l * 0.1), Vector3(heel_w if heel_w > 0.0 else w * 0.84, heel_h, l * 0.62), FOOT_SOCK)
	_foot_part(leg, _cyl(0.5, 0.5, 1.0), Vector3(cx, (0.04 + ankle_top) * 0.5, cz - l * 0.12), Vector3(ankle_w if ankle_w > 0.0 else w * 0.66, ankle_top - 0.04, ankle_w if ankle_w > 0.0 else w * 0.66), FOOT_SOCK)
	# the strap: a V from the toe post (front, between the big toe and the next) up over the foot's sides
	# and down into the sole there (the user: ends left in the air read as a broken strap), thin
	var post := Vector3(cx - w * 0.04, sole_h + 0.03, cz + l * 0.45)
	for side in [-1.0, 1.0]:
		# each side an arch over the foot: a curve from the post to the sole's edge, lifted in the middle
		# its foot on the sole's top, inside the rim (the user: strap pixels over the sole)
		var foot_of := Vector3(cx + side * w * 0.38, sole_h + 0.016, cz + l * 0.0)
		var lift := Vector3(cx + side * w * 0.3, sole_h + 0.085, cz + l * 0.16)
		if side < 0.0:
			# the far side (-x, away from the camera in the front picture): over the instep's top and
			# down into the sock there, hidden; along the foot's edge it stood up by the hem as a stray
			# strap end (the user: seen from the left, no strap on the far corner)
			foot_of = Vector3(cx - w * 0.22, sole_h + 0.02, cz + l * 0.02)
			lift = Vector3(cx - w * 0.1, sole_h + 0.1, cz + l * 0.2)
		var prev := post
		for k in range(1, 7):
			var t := k / 6.0
			var q := post.lerp(lift, t).lerp(lift.lerp(foot_of, t), t)
			_strap(leg, prev, q, k < 6)
			prev = q


## One straight piece of strap from a to b, thin.
func _strap(leg: Node3D, a: Vector3, b: Vector3, overlap := true) -> void:
	var along := b - a
	var up := Vector3.UP if absf(along.normalized().y) < 0.95 else Vector3.FORWARD
	var bas := Basis.looking_at(along.normalized(), up)
	var part := _foot_part(leg, BoxMesh.new(), Vector3.ZERO, Vector3.ONE, FOOT_STRAP)
	strap_parts.append(part)
	# pieces overlap at their joints; the last stops at its end, on the sole, not past it
	var extra := 0.024 if overlap else 0.0
	part.transform = Transform3D(bas * Basis.from_scale(Vector3(0.03, 0.03, along.length() + extra)), (a + b) * 0.5 - along.normalized() * extra * 0.25 * (0.0 if overlap else 1.0))


func _cyl(top: float, bottom: float, height: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.radial_segments = 24
	return c


func _sphere(half := false) -> SphereMesh:
	var sp := SphereMesh.new()
	sp.radius = 0.5
	sp.height = 0.5 if half else 1.0
	sp.is_hemisphere = half
	sp.radial_segments = 24
	sp.rings = 12
	return sp


func _foot_part(leg: Node3D, mesh: Mesh, at: Vector3, size: Vector3, col: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.scale = size
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("to_light", to_light)
	m.set_shader_parameter("base", col)
	part.material_override = m
	leg.add_child(part)
	return part


## A mesh's box in `top`'s space (the nodes are not in the tree yet: the transforms multiplied up).
func _box_in(mi: MeshInstance3D, top: Node3D) -> AABB:
	var t := Transform3D.IDENTITY
	var n: Node = mi
	while n != null and n != top:
		t = (n as Node3D).transform * t
		n = n.get_parent()
	return t * mi.get_aabb()


func _process(_delta: float) -> bool:
	wait -= 1
	if wait > 0:
		return false
	var j: Array = jobs.pop_front()
	var img := sv.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	if ss > 1:
		img = _majority(img)
	if not j[2]:
		img = _outlined(img)
		if bathe:
			_water(img)
			_cool(img)
		last = img
	else:
		img.blend_rect(last, Rect2i(0, 0, W, H), Vector2i.ZERO)
	img.save_png(_abs("%s/%s_%s%s.png" % [out, j[0], j[1], "_grass" if j[2] else ""]))
	if jobs.is_empty():
		print("chibi3d_preview: wrote %d pictures to %s" % [WAYS.size() * (1 if bathe else 12 if act else 5 if towel else 2 * (1 + walk_frames)), out])
		return true
	_next()
	return false


func _next() -> void:
	var j: Array = jobs[0]
	fig.rotation_degrees.y = WAYS[j[0]]
	# the soft hair's round head follows the figure as it turns (in world space, like wp)
	var head := fig.transform * (fig.get_child(0) as Node3D).transform * Vector3(0.0, soft_head.x, 0.0)
	for m: ShaderMaterial in soft_mats:
		m.set_shader_parameter("soft_centre", head)
	for b: Node3D in chest_parts:
		b.visible = j[0] in ["down", "right", "front"]
	for b: Node3D in strap_parts:
		b.visible = strap_back or j[0] in ["down", "right", "front"]
	_pose(j[1])
	ground.visible = j[2]
	wait = 4


## The picture rendered ss times larger brought down to W x H: each ss x ss block becomes the colour
## most of it has (colours alike to 5 bits a channel counted as one, their mean taken; clear counted
## too). One sample a pixel caught whichever texel it hit, so small painted parts (Shino's eyes: their
## edges blend the pupil, the white and the skin in the texture) came out in odd mixed colours that
## changed from frame to frame; the block's commonest colour keeps them crisp and steady.
func _majority(big: Image) -> Image:
	var o := Image.create(W, H, false, Image.FORMAT_RGBA8)
	for y in H:
		for x in W:
			var count := {}
			var sums := {}
			for dy in ss:
				for dx in ss:
					var c := big.get_pixel(x * ss + dx, y * ss + dy)
					var k := -1
					if c.a >= 0.5:
						k = (int(c.r * 31.0) << 10) | (int(c.g * 31.0) << 5) | int(c.b * 31.0)
					count[k] = count.get(k, 0) + 1
					sums[k] = (sums.get(k, Color(0, 0, 0, 0)) as Color) + c
			var best := -2
			for k: int in count:
				if best == -2 or count[k] > count[best]:
					best = k
			if best == -1:
				o.set_pixel(x, y, Color(0, 0, 0, 0))
			else:
				var m: Color = sums[best] / float(count[best])
				o.set_pixel(x, y, Color(m.r, m.g, m.b, 1.0))
	return o


## A one-pixel ink line round the figure: every clear pixel next to a solid one (four ways).
func _outlined(img: Image) -> Image:
	var o := img.duplicate() as Image
	for y in H:
		for x in W:
			if img.get_pixel(x, y).a > 0.5:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + d
				if q.x >= 0 and q.y >= 0 and q.x < W and q.y < H and img.get_pixel(q.x, q.y).a > 0.5:
					o.set_pixel(x, y, INK)
					break
	return o


# ---- the stage: camera, light, grass ----

func _stage() -> void:
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = ORTHO
	var p := deg_to_rad(PITCH)
	var y := deg_to_rad(YAW)
	var target := Vector3(0, aim, 0)
	var eye := target + Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p)) * 12.0
	cam.transform = Transform3D(Basis.looking_at(target - eye), eye)   # not in the tree yet: no look_at
	cam.current = true
	sv.add_child(cam)
	# the light from the picture's upper left and toward the eye
	var b := cam.transform.basis
	cam_right = b.x
	to_light = (-b.x * 0.55 + Vector3.UP * 0.75 + b.z * 0.55).normalized()
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.shadow_bias = 0.08
	sun.transform = Transform3D(Basis.looking_at(-to_light), to_light * 6.0)
	sv.add_child(sun)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color8(170, 170, 190)
	e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.environment = e
	sv.add_child(env)
	ground = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color8(122, 176, 88)
	gm.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	gm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	ground.material_override = gm
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sv.add_child(ground)


# ---- poses ----

func _pose(pose: String) -> void:
	var t := 0.0
	var walking := pose.begins_with("walk")
	if walking:
		t = int(pose.substr(4)) / float(walk_frames) * TAU
	for i in 2:
		var s := 1.0 if i == 0 else -1.0
		var leg: Node3D = legs[i]
		leg.position.z = (gait_step * sin(t) * s) if walking else 0.0
		leg.position.y = max(0.0, gait_lift * cos(t) * s) if walking else 0.0
		var arm: Node3D = arms[i]
		var swing := (-gait_arm * sin(t) * s) if walking else 0.0
		arm.rotation_degrees.x = swing * arm_back if swing > 0.0 else swing   # + is back
		arm.rotation_degrees.z = -signf(arm.position.x) * arms_in
	for m: ShaderMaterial in body_mats:
		m.set_shader_parameter("gait_on", 1.0 if walking and gait_amp != Vector3.ZERO else 0.0)
		m.set_shader_parameter("gait", t)
	# the bob is one whole screen pixel, so the face lands on the same pixels, one row up
	upper.position = Vector3(0.0, (ORTHO / H / cos(deg_to_rad(PITCH))) * roundf(absf(sin(t))) if walking else 0.0, 0.0)
	# the sway onto the standing foot (the one going back): the whole body over the feet moved across the
	# picture by whole pixels (gait_amp.y of them), so the face is the same picture, only moved, and
	# nothing opens between the body and the sleeves (bending the mesh left dark specks there)
	if walking and gait_amp.y != 0.0:
		var px := -roundf(cos(t)) * gait_amp.y * ORTHO / H
		upper.position += fig.basis.inverse() * cam_right * px
	if act:
		_act(pose)
	if towel:
		towel_upper.position.y = upper.position.y
		for i in 2:
			var s := 1.0 if i == 0 else -1.0
			var leg: Node3D = towel_legs[i]
			leg.position.z = (0.09 * sin(t) * s) if walking else 0.0
			leg.position.y = TOWEL_HIP + (max(0.0, 0.04 * cos(t) * s) if walking else 0.0)
			var arm: Node3D = towel_arms[i]
			arm.rotation_degrees.x = (-18.0 * sin(t) * s) if walking else 0.0


# ---- the bathe pose (FigureArt._bathe's layout: the head and bare shoulders over the water, a towel
# folded on the crown, the water across the picture's bottom rows) ----

const CHEST_R := 0.15               # the chest's rounds: radius, apart, height under the chin, forward
const CHEST_X := 0.15
const CHEST_Y := -0.33
const CHEST_Z := 0.21
const CHEST_SOFTEN := 0.3           # their light bent toward the shoulders' (0.5 lost the shape of the user's
                                    # picture, none left hard seams down them that read as muscles: the user)
const NECK_R := 0.11                # the neck's radius under the chin
# the neck's shading soft (the user: soft and delicate, not muscled): its foot flaring into the shoulders
# (no crease where they meet), a faint pink rim (a full one drew dark lines down its sides), and only a
# faint chin shadow round its foot on the shoulders (half strength ringed it like a muscle)
const NECK_FLARE := 1.6
const NECK_RIM := 0.15
const NECK_SOFTEN := 0.6            # its light bent toward the shoulders' (the cylinder's sides drew light and dark stripes)
const SHOULDER_NECK := 0.15
const SHOULDER_RY := 0.2            # the shoulders' half-height (before BODY_SCALE): flat, sloping out
const SHOULDER_DROP := 0.38         # the shoulders' middle under the chin (before BODY_SCALE)
const CHIN := 1.24                  # the model's height just under the chin: nothing of it drawn below
const SINK_PX := 34                 # how far the model is lowered, whole pixels (the face's pixels kept as in
                                    # the standing pictures): the shoulders' top about 10 px over the water
const BODY_SCALE := 0.8             # the shoulders and chest at 0.8 of the size first made (the user: her body
                                    # too big, then 0.6 too small; the head stays its standing size, 53 px)
const SURFACE := 120                # the water's lit ripple row (FigureArt: FOOT - 1, at four times)
const TOWEL := Color("f2f0ea")      # FigureArt.TOWEL
# the towel lies on the head's crown in front of the bun (the user: on the head, not on the bun), in
# the model's space: the head's hair peaks at y 2.14 over z 0.1-0.3, the bun stands behind from z 0.03
# moved forward from z 0.22 (the user: further to the front), where the hair falls away (2.13 at z 0.35)
const TOWEL_AT := Vector3(0.0, 2.135, 0.34)
const TOWEL_TILT := 16.0            # degrees, its front end down with the head's round
const COOL := Color8(52, 84, 120)   # the body's dark pixels lean this way (the user: not pitch black, bluish
                                    # to go with the water; only the body: the head is not in the water)
const COOL_BELOW := 0.36            # pixels darker than this (luminance 0..1) are cooled, the darker the more
const COOL_MOST := 0.45             # the share of COOL in the darkest
const BODY_TOP := 15                # the body's rows: from this many over the ripple (under the chin and the
                                    # nape's hair) down to it
const WATER_EDGE := Color("3f7f7c")  # the outline where she meets the water: a deep shade of the water
const SIDE_ROWS := 12               # the rows over the ripple, from just under the chin, whose outline fades to the water's
const WATERLINE_ROWS := 4           # the rows over the ripple tinted toward the water
const WATERLINE_TINT := 0.4         # the skin's share of the water's colour on the row touching it
const WATERLINE_TONE := Color("8cc6bf")  # that colour: between the water and its ripple (the water alone went grey)


## The bare shoulders under the head and the towel on the crown in front of the bun, and the body below the chin cut off.
func _bath_parts(scene: Node3D, holder: Node3D) -> void:
	var chin := CHIN - SINK_PX * ORTHO / H / cos(deg_to_rad(PITCH))   # the chin's height in the picture
	holder.position.y = chin - CHIN
	if bathe_scan:
		_bath_scan(scene, holder)
		return
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m := mi.get_surface_override_material(s) as ShaderMaterial
			if m != null:
				m.set_shader_parameter("clip_y", chin)
	var shoulders := MeshInstance3D.new()           # down into the water, under the cut at the chin
	shoulders.mesh = SphereMesh.new()
	var skin := ShaderMaterial.new()
	skin.shader = Shader.new()
	skin.shader.code = SKIN_SHADER
	skin.set_shader_parameter("to_light", to_light)
	shoulders.material_override = skin
	# a slim neck down from the chin, then flat shoulders sloping out from it, their round foot over the
	# water (the user's pick, 2026-12-07, after a straight body, one round body set low and a long neck
	# were tried: the last "a long-necked ghost")
	shoulders.scale = Vector3(0.84, SHOULDER_RY * 2.0, 0.5) * BODY_SCALE   # a SphereMesh is 1 across
	skin.set_shader_parameter("neck_amount", SHOULDER_NECK)
	shoulders.position = Vector3(0.0, CHIN - SHOULDER_DROP * BODY_SCALE, 0.0)
	holder.add_child(shoulders)
	var neck_mat := skin.duplicate() as ShaderMaterial
	neck_mat.set_shader_parameter("neck_amount", 0.0)
	neck_mat.set_shader_parameter("rim_amount", NECK_RIM)
	neck_mat.set_shader_parameter("soften", NECK_SOFTEN)
	var neck := MeshInstance3D.new()
	var nm := CylinderMesh.new()
	nm.top_radius = NECK_R
	nm.bottom_radius = NECK_R * NECK_FLARE
	nm.height = SHOULDER_DROP * BODY_SCALE + 0.1
	neck.mesh = nm
	neck.material_override = neck_mat
	neck.position = Vector3(0.0, CHIN - nm.height * 0.5 + 0.08, 0.02)
	holder.add_child(neck)
	# her chest (the user): two soft rounds on the front of the shoulders, their lower half under the
	# water, the same skin with no chin shadow; the shading alone draws them, no lines
	var chest := skin.duplicate() as ShaderMaterial
	chest.set_shader_parameter("neck_amount", 0.0)
	chest.set_shader_parameter("rim_amount", 0.0)
	chest.set_shader_parameter("soften", CHEST_SOFTEN)
	for side in [-1.0, 1.0]:
		var b := MeshInstance3D.new()
		b.mesh = SphereMesh.new()
		b.material_override = chest
		b.scale = Vector3.ONE * CHEST_R * 2.0 * BODY_SCALE
		b.position = Vector3(side * CHEST_X, CHEST_Y, CHEST_Z) * BODY_SCALE + Vector3(0.0, CHIN, 0.0)
		holder.add_child(b)
		chest_parts.append(b)
	var towel := BoxMesh.new()
	towel.size = Vector3(0.44, 0.03, 0.26)
	var t := _part(towel, TOWEL)
	t.position = scene.position + TOWEL_AT
	t.rotation_degrees.x = TOWEL_TILT
	holder.add_child(t)


## The bathe pose with the scanned body's own shoulders: nothing added but the towel on the head; the
## body under the chin scaled by bathe_scan_scale about the chin's middle, its towel painted as skin.
func _bath_scan(scene: Node3D, holder: Node3D) -> void:
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		if n.begins_with("torso") or n.begins_with("arm"):
			for s in mi.mesh.get_surface_count():
				var m := mi.get_surface_override_material(s) as ShaderMaterial
				if m != null:
					m.set_shader_parameter("whiten", 1.0)
	for n in ["torso", "arm_L", "arm_R"]:
		var node := scene.find_child(n + "*", true, false) as Node3D
		if node != null and bathe_scan_scale != 1.0:
			var pivot := Vector3(0.0, CHIN, 0.22)   # the neck's middle (Blender's -y front is +z here)
			node.transform = Transform3D(Basis.from_scale(Vector3.ONE * bathe_scan_scale), pivot - pivot * bathe_scan_scale) * node.transform
	var towel := BoxMesh.new()
	towel.size = Vector3(0.44, 0.03, 0.26)
	var t := _part(towel, TOWEL)
	t.position = scene.position + TOWEL_AT
	t.rotation_degrees.x = TOWEL_TILT
	holder.add_child(t)


## A mesh in the two-tone shader in one flat colour, kept from the body's cut.
func _part(mesh: Mesh, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("to_light", to_light)
	m.set_shader_parameter("base", col)
	mi.material_override = m
	return mi


## Her waterline (SURFACE): the rows over it in the water's shades (_waterline), nothing below it.
func _water(img: Image) -> void:
	_waterline(img)
	# no water strip drawn under her (the user: the light-blue bar under the figure taken out): the
	# picture ends at the water's surface and the bath's own water shows below
	img.fill_rect(Rect2i(0, SURFACE, W, H - SURFACE), Color(0, 0, 0, 0))


## Where she meets the water (the user: the pixels touching the water in the water's shades, not black):
## in the rows just over the ripple the ink outline turns a deep water teal, the skin takes on some of
## the water's colour (more the nearer it is), so she sits in the water rather than on it.
func _waterline(img: Image) -> void:
	# the shoulders' sides above that (the user, marked on a frame): their ink fades into the water's
	# shade from under the chin down, half way there at the top
	for y in range(SURFACE - SIDE_ROWS, SURFACE - WATERLINE_ROWS):
		var t := 0.5 + 0.5 * float(y - (SURFACE - SIDE_ROWS)) / float(SIDE_ROWS - WATERLINE_ROWS)
		for x in W:
			if img.get_pixel(x, y).is_equal_approx(INK):
				img.set_pixel(x, y, INK.lerp(WATER_EDGE, t))
	for i in WATERLINE_ROWS:
		var y := SURFACE - 1 - i                      # 0: the row on the ripple
		var tint := WATERLINE_TINT * (1.0 - float(i) / WATERLINE_ROWS)
		for x in W:
			var c := img.get_pixel(x, y)
			if c.a < 0.5:
				continue
			if c.is_equal_approx(INK):
				img.set_pixel(x, y, WATER_EDGE)
			else:
				img.set_pixel(x, y, c.lerp(WATERLINE_TONE, tint))


## The body's dark pixels (its outline) lifted a little toward a deep blue, the darker the more, so
## nothing under the chin is pitch black beside the water.
func _cool(img: Image) -> void:
	for y in range(SURFACE - BODY_TOP, SURFACE):
		for x in W:
			var c := img.get_pixel(x, y)
			if c.a < 0.5:
				continue
			var lum := (c.r + c.g + c.b) / 3.0
			if lum >= COOL_BELOW:
				continue
			img.set_pixel(x, y, c.lerp(COOL, COOL_MOST * (1.0 - lum / COOL_BELOW)))


# ---- the towel pose (the sento's bath maps, where everyone goes wrapped in a bath towel: the outfit
# "towel", FarmerLooks.towel_look): her own head, a bath towel wrapped from under the arms to above the
# knees, bare shoulders, arms and legs, bare feet. The model's kimono body, sleeves and sandals are left
# out; the new body is made of simple rounds in the same light, about the model's own measures (the
# kimono 0.52 across, the sleeves hanging from 1.15 to 0.53, the chin at CHIN) ----

const TOWEL_COLOR := Color("eeeae2")  # FarmerLooks.TOWEL
const TOWEL_TOP := 1.10             # the towel's top edge, under the arms
const TOWEL_HEM := 0.46             # its hem, above the knees
const TOWEL_R := 0.29               # its half-width at the top (0.32 at the hem), squashed front to back
const TOWEL_HIP := 0.50             # the legs' pivots
const TOWEL_SHOULDER := Vector2(0.29, 1.09)   # the arms' pivots: out from the middle, up


func _towel_parts(scene: Node3D, holder: Node3D) -> void:
	for n: Node3D in arms + legs:
		n.visible = false
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m := mi.get_surface_override_material(s) as ShaderMaterial
			if m != null:
				m.set_shader_parameter("clip_y", CHIN)
	var skin := ShaderMaterial.new()
	skin.shader = Shader.new()
	skin.shader.code = SKIN_SHADER
	skin.set_shader_parameter("to_light", to_light)
	skin.set_shader_parameter("neck_amount", 0.0)
	skin.set_shader_parameter("rim_amount", 0.35)
	var cloth := ShaderMaterial.new()
	cloth.shader = shader
	cloth.set_shader_parameter("to_light", to_light)
	cloth.set_shader_parameter("base", TOWEL_COLOR)
	towel_upper = Node3D.new()
	holder.add_child(towel_upper)
	# the neck and the shoulders over the towel
	var neck := MeshInstance3D.new()
	var nm := CylinderMesh.new()
	nm.top_radius = 0.075
	nm.bottom_radius = 0.1
	nm.height = CHIN + 0.06 - TOWEL_TOP
	neck.mesh = nm
	neck.material_override = skin
	neck.position = Vector3(0.0, TOWEL_TOP + nm.height * 0.5, 0.0)
	towel_upper.add_child(neck)
	var sh := MeshInstance3D.new()
	sh.mesh = SphereMesh.new()
	sh.material_override = skin
	sh.scale = Vector3(0.6, 0.2, 0.38)
	sh.position = Vector3(0.0, TOWEL_TOP + 0.01, 0.0)
	towel_upper.add_child(sh)
	# the towel
	var tw := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = TOWEL_R
	tm.bottom_radius = TOWEL_R + 0.03
	tm.height = TOWEL_TOP - TOWEL_HEM
	tw.mesh = tm
	tw.material_override = cloth
	tw.scale = Vector3(1.0, 1.0, 0.8)
	tw.position = Vector3(0.0, (TOWEL_TOP + TOWEL_HEM) * 0.5, 0.0)
	towel_upper.add_child(tw)
	# the arms, hanging from the shoulders, a little out from the towel
	for side in [1.0, -1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(side * TOWEL_SHOULDER.x, TOWEL_SHOULDER.y, 0.0)
		pivot.rotation_degrees.z = side * 9.0
		towel_upper.add_child(pivot)
		var arm := MeshInstance3D.new()
		var am := CapsuleMesh.new()
		am.radius = 0.062
		am.height = 0.5
		arm.mesh = am
		arm.material_override = skin
		arm.position = Vector3(0.0, -0.24, 0.0)
		pivot.add_child(arm)
		var hand := MeshInstance3D.new()
		hand.mesh = SphereMesh.new()
		hand.material_override = skin
		hand.scale = Vector3.ONE * 0.13
		hand.position = Vector3(0.0, -0.48, 0.0)
		pivot.add_child(hand)
		towel_arms.append(pivot)
	# the legs from under the towel, bare feet
	for side in [1.0, -1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(side * 0.11, TOWEL_HIP, 0.0)
		holder.add_child(pivot)
		var leg := MeshInstance3D.new()
		var lm := CapsuleMesh.new()
		lm.radius = 0.088
		lm.height = TOWEL_HIP
		leg.mesh = lm
		leg.material_override = skin
		leg.position = Vector3(0.0, -TOWEL_HIP * 0.5 + 0.04, 0.0)
		pivot.add_child(leg)
		var foot := MeshInstance3D.new()
		foot.mesh = SphereMesh.new()
		foot.material_override = skin
		foot.scale = Vector3(0.15, 0.09, 0.3)
		foot.position = Vector3(0.0, -TOWEL_HIP + 0.045, 0.0)   # heel to toe about the leg: the foot line the same front and back
		pivot.add_child(foot)
		towel_legs.append(pivot)


# ---- the action poses (--pose=act) ----

const ROD := Color8(176, 138, 78)        # a bamboo rod and the ferry pole: dry cane
const LINE := Color8(232, 228, 216)
const NET := Color8(214, 200, 166)       # the net's twine
var JACKET := Color8(1, 12, 30)        # --act-cap-colour=r,g,b (0-255; Mio's tl4 model, 2026-12-11: a lighter navy). Mio's jacket's navy as lit here: her pictures' sleeve, 031d42-072145 (4, 30, 66 came out grey-blue)
var act_cap := Vector3(0.2, 0.42, 0.24)
var pole_cap := 0.0
var act_caps := []   # the two navy pieces; the right one hidden in the pole poses with --pole-arm (its arm
					 # from another model brings its own side: the piece stood out beside the obi, the user)  # --act-cap=x,y,z: the size of that navy piece
# the arms for each pose: [forward raise (degrees), turned in (degrees)] for arm_L and arm_R
const ACT_ARMS := {
	"fish0": [[70.0, 18.0], [70.0, 18.0]], "fish1": [[60.0, 18.0], [60.0, 18.0]],
	"work0": [[62.0, 22.0], [50.0, 22.0]], "work1": [[50.0, 22.0], [62.0, 22.0]],
	"pole0": [[12.0, -5.0], [84.0, -4.0]], "pole1": [[8.0, -5.0], [48.0, -4.0]],
}


func _act_props() -> void:
	for arm: Node3D in arms:
		var low := AABB()
		var first := true
		for mi: MeshInstance3D in arm.find_children("*", "MeshInstance3D", true, false) + ([arm] if arm is MeshInstance3D else []):
			var box := _box_in(mi, arm)
			low = box if first else low.merge(box)
			first = false
		hand_local.append(Vector3(low.get_center().x, low.position.y + 0.04, low.get_center().z))
		var sum := Vector3.ZERO
		var cnt := 0
		for mi: MeshInstance3D in arm.find_children("*", "MeshInstance3D", true, false) + ([arm] if arm is MeshInstance3D else []):
			var t := Transform3D.IDENTITY
			var n: Node = mi
			while n != null and n != arm:
				t = (n as Node3D).transform * t
				n = n.get_parent()
			for si in mi.mesh.get_surface_count():
				for v: Vector3 in mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
					var w: Vector3 = t * v
					if w.y < low.position.y + 0.09:
						sum += w
						cnt += 1
		fist_local.append(sum / maxf(cnt, 1))
	# the body's side where each arm was cut off the scan, uncovered when the arm comes forward: a
	# grey-blue patch with dark marks from behind (the scan's hidden armpit); a rounded piece of her
	# jacket's navy over it, on the body under the shoulder
	for arm: Node3D in arms:
		var cap := _part(_sphere(), JACKET)
		cap.scale = act_cap
		cap.position = arm.position + Vector3(-signf(arm.position.x) * 0.03, -0.17, -0.02)
		arm.get_parent().add_child(cap)
		act_caps.append(cap)
	for pose in ACT_POSES:
		var holder := Node3D.new()
		holder.name = "prop_" + pose
		fig.add_child(holder)
		props[pose] = holder
		var kind := pose.substr(0, pose.length() - 1)
		if kind == "fish":
			holder.add_child(_part(_cyl(0.012, 0.02, 1.0), ROD))
			var line := _part(_cyl(0.012, 0.012, 1.0), LINE)   # thick enough for one screen pixel (0.004 vanished in the 96 x 128 picture)
			line.name = "line"
			holder.add_child(line)
		elif kind == "work":
			holder.add_child(_net())
		else:
			holder.add_child(_part(_cyl(0.032, 0.032, 1.0), ROD))


## A square of net: a grid of thin twine bars, 0.5 across, its mesh 0.06 apart.
func _net() -> Node3D:
	var n := Node3D.new()
	var steps := 8
	for i in steps + 1:
		var f := -0.25 + 0.5 * i / steps
		var a := _part(BoxMesh.new(), NET)
		a.scale = Vector3(0.5, 0.012, 0.012)
		a.position = Vector3(0.0, f, 0.0)
		n.add_child(a)
		var b := _part(BoxMesh.new(), NET)
		b.scale = Vector3(0.012, 0.5, 0.012)
		b.position = Vector3(f, 0.0, 0.0)
		n.add_child(b)
	return n


## A thin straight part from a to b (a cylinder mesh 1 high along y, scaled), in its parent's space.
func _span(part: Node3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var up := d.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var fwd := side.cross(up)
	part.transform = Transform3D(Basis(side, up * d.length(), fwd), (a + b) * 0.5)


func _act(pose: String) -> void:
	for k in props:
		props[k].visible = k == pose
	if not props.has(pose):
		return
	if act_caps.size() == 2:   # --pole-cap=k: the right piece that much smaller in the pole poses with --pole-arm
		var small := pose.begins_with("pole") and pole_arm.size() == 6
		(act_caps[1] as Node3D).scale = act_cap * (pole_cap if small else 1.0)
		(act_caps[1] as Node3D).visible = not small or pole_cap > 0.0
	for i in 2:
		var arm: Node3D = arms[i]
		arm.rotation = Vector3.ZERO   # clear the fishing pose's turn (_aim_fist sets the whole basis)
		var ang: Array = ACT_ARMS[pose][i]
		if pose.begins_with("work") and work_arms.size() == 8:
			var w := 4 * int(pose.substr(4)) + 2 * i
			ang = [work_arms[w], work_arms[w + 1]]
		if pose.begins_with("fish") and fish_hands.size() == 8:
			var fh := 4 * int(pose.substr(4)) + 2 * i
			ang = [fish_hands[fh], fish_hands[fh + 1]]
		if pose.begins_with("fish") and fish_model.size() == 7:
			ang = [0.0, 0.0]
		if pose.begins_with("fish") and fish_arm.size() == 6:
			if i == 1:
				var fk := 3 * int(pose.substr(4))
				ang = [fish_arm[fk], fish_arm[fk + 1], fish_arm[fk + 2]]
			else:
				ang = [0.0, 0.0]
		if i == 1 and pose.begins_with("pole") and pole_hands.size() == 6:
			var ph := 2 * int(pose.substr(4))
			ang = [pole_hands[ph], pole_hands[ph + 1]]
		if i == 1 and pose.begins_with("pole") and pole_arm.size() == 6:
			# --pole-arm: a model whose right arm is already held out to the pole (Mio's, arm_swap.py),
			# swung about the upright at the shoulder (yaw, out to her side), so its sleeve still hangs
			var k := 3 * int(pose.substr(4))
			ang = [pole_arm[k], pole_arm[k + 1], pole_arm[k + 2]]
		if act_still and not (i == 1 and pose.begins_with("pole") and pole_arm.size() == 6):
			ang = [0.0, 0.0]
		arm.rotation_degrees.x = -float(ang[0])   # forward, in front of the body (+z is her front)
		arm.rotation_degrees.z = -signf(arm.position.x) * float(ang[1])
		if ang.size() > 2:
			arm.rotation_degrees.y = -signf(arm.position.x) * float(ang[2])
	var h := []
	for i in 2:   # the hands in the figure's space (multiplied up: the first frame comes before the tree is ready)
		var t := Transform3D.IDENTITY
		var n: Node = arms[i]
		while n != null and n != fig:
			t = (n as Node3D).transform * t
			n = n.get_parent()
		h.append(t * (hand_local[i] as Vector3))
	var mid: Vector3 = (h[0] + h[1]) * 0.5
	var holder: Node3D = props[pose]
	holder.transform = Transform3D.IDENTITY
	var kind := pose.substr(0, pose.length() - 1)
	var parts := holder.get_children()
	if kind == "fish" and fish_arm.size() == 6:
		var ta := Transform3D.IDENTITY
		var na: Node = arms[1]
		while na != null and na != fig:
			ta = (na as Node3D).transform * ta
			na = na.get_parent()
		var ga: Vector3 = ta * pole_fist
		var da := Vector3(fish_dir[0], fish_dir[1] if pose == "fish0" else fish_dip, fish_dir[2]).normalized()
		var butta: Vector3 = ga - da * fish_butt
		var tipa: Vector3 = ga + da * (fish_dir[3] if fish_dir.size() > 3 else 1.05)   # --fish-dir's 4th: the rod's length past the fist
		_span(parts[0], butta, tipa)
		_span(parts[1], tipa, Vector3(tipa.x, 0.15, tipa.z))
	elif kind == "fish" and fish_model.size() == 7:
		var g := Vector3(fish_model[0], fish_model[1], fish_model[2])
		var dm := Vector3(fish_model[3], fish_model[4] if pose == "fish0" else fish_model[6], fish_model[5]).normalized()
		var eye3 := Vector3(sin(deg_to_rad(YAW)) * cos(deg_to_rad(PITCH)), sin(deg_to_rad(PITCH)), cos(deg_to_rad(YAW)) * cos(deg_to_rad(PITCH)))
		var back3 := -(fig.basis.inverse() * eye3).normalized() * fish_rod_away
		var butt3: Vector3 = g - dm * fish_butt + back3
		var tip3: Vector3 = g + dm * 0.95 + back3
		_span(parts[0], butt3, tip3)
		_span(parts[1], tip3, Vector3(tip3.x, 0.15, tip3.z))
	elif kind == "fish" and fish_hands.size() == 8:
		var eye2 := Vector3(sin(deg_to_rad(YAW)) * cos(deg_to_rad(PITCH)), sin(deg_to_rad(PITCH)), cos(deg_to_rad(YAW)) * cos(deg_to_rad(PITCH)))
		var back2 := -(fig.basis.inverse() * eye2).normalized() * fish_rod_away
		var f1: Vector3 = h[1]
		# the rod out over the water ahead and to her right as the set-line rod (tip up in fish0, dipped
		# in fish1), through the right fist; the left arm turned (a search over its raise and turn) so its
		# fist comes nearest that line
		var dr := Vector3(-0.35, 0.75 if pose == "fish0" else fish_dip, 1.0).normalized()
		var res := _fist_to_line(0, f1, dr, -0.06)
		var best: float = res[0]
		var bang: Vector2 = res[1]
		var f0: Vector3 = res[2]
		print("fish ", pose, " left fist off the rod ", snappedf(best, 0.001), " at ", bang)
		var a0 := (f0 - f1).dot(dr)
		var butt2: Vector3 = f1 + dr * (a0 - fish_butt) + back2
		var tip2: Vector3 = f1 + dr * 0.95 + back2
		_span(parts[0], butt2, tip2)
		_span(parts[1], tip2, Vector3(tip2.x, 0.15, tip2.z))
	elif kind == "fish":
		# out over the water ahead and to her right, the tip up (0) or dipped (1), its grip through both
		# fists: each arm turned at the shoulder so its fist lands on the rod's line, the right one further
		# up it (the user: the rod beside her hands, not in them)
		var dir := Vector3(-0.35, 0.75 if pose == "fish0" else fish_dip, 1.0).normalized()
		# the grip out in front of her, toward her right side, between waist and chest (fish_grip: from
		# the shoulders' middle, +z her front, -x her right)
		var grip := (_shoulder(0) + _shoulder(1)) * 0.5 + fish_grip
		var on := []
		for i in 2:
			on.append(_aim_fist(i, grip, dir, 0.07 if i == 1 else -0.07))
		# drawn a little behind the fists' middles straight away from the camera, so it stays where it is
		# in the picture and the hands close over it (through their middles the thin hands only covered
		# its lower edge: the rod read as lying across them)
		var eye := Vector3(sin(deg_to_rad(YAW)) * cos(deg_to_rad(PITCH)), sin(deg_to_rad(PITCH)), cos(deg_to_rad(YAW)) * cos(deg_to_rad(PITCH)))
		var back := -(fig.basis.inverse() * eye).normalized() * fish_rod_away   # the figure is scaled: its basis only for the direction
		var butt: Vector3 = grip + dir * (minf(on[0], on[1]) - 0.16) + back
		var tip := grip + dir * 0.95 + back
		_span(parts[0], butt, tip)
		_span(parts[1], tip, Vector3(tip.x, 0.15, tip.z))
	elif kind == "work":
		var n: Node3D = parts[0]
		# hanging from her hands, its top edge in them, leaning a little toward her
		n.transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(-20.0), 0.0, 0.0)), mid + Vector3(0.0, -0.17, 0.05))
	elif pole_hands.size() == 6:
		var f1p := _fist_at(1)
		var dp := Vector3(-pole_hands[4], 1.0, pole_hands[5]).normalized()
		var rp := _fist_to_line(0, f1p, -dp, -0.05)
		print("pole ", pose, " left fist off the pole ", snappedf(rp[0], 0.001), " at ", rp[1])
		var foot2 := f1p + dp * ((0.02 - f1p.y) / dp.y)
		var top2 := f1p + dp * ((2.75 - f1p.y) / dp.y)
		_span(parts[0], foot2, top2)
	else:
		# the pole upright at her right side through her right hand (arm_R), clear of her face, leaning a
		# little forward, its foot on the ground
		var at: Vector3 = h[1] + Vector3(-0.04, 0.0, 0.04)
		var d := Vector3(0.0, 1.0, -0.1).normalized()
		if pole_fist != Vector3.ZERO:
			# --pole-fist: the fist's middle in the arm's own space (the modelled grip): the pole upright
			# through it
			var t := Transform3D.IDENTITY
			var n: Node = arms[1]
			while n != null and n != fig:
				t = (n as Node3D).transform * t
				n = n.get_parent()
			at = t * pole_fist
			d = Vector3.UP
			if pose == "pole1" and pole_lean != Vector2.ZERO:
				d = Vector3(pole_lean.x, 1.0, pole_lean.y).normalized()
			elif pose == "pole0" and pole_lean0 != Vector2.ZERO:
				d = Vector3(pole_lean0.x, 1.0, pole_lean0.y).normalized()
		var foot := at + d * ((0.02 - at.y) / d.y)
		var top := at + d * ((2.75 - at.y) / d.y)
		_span(parts[0], foot, top)



## Arm i turned (a search over its forward raise 0-120 and turn in -10-110 degrees) so its fist comes
## nearest the line through p along d, on the far side of p (along d below `before`): [distance, the
## angles, the fist's place]. The arm is left turned so.
func _fist_to_line(i: int, p: Vector3, d: Vector3, before: float) -> Array:
	var arm0: Node3D = arms[i]
	var best := INF
	var bang := Vector2(arm0.rotation_degrees.x, arm0.rotation_degrees.z)
	for fx in range(0, 121, 3):
		for tz in range(-10, 111, 3):
			arm0.rotation_degrees.x = -float(fx)
			arm0.rotation_degrees.z = -signf(arm0.position.x) * float(tz)
			var q := _fist_at(i)
			var along := (q - p).dot(d)
			var dist := (q - p - d * along).length() + (0.0 if along < before else 0.5)
			if dist < best:
				best = dist
				bang = Vector2(arm0.rotation_degrees.x, arm0.rotation_degrees.z)
	arm0.rotation_degrees.x = bang.x
	arm0.rotation_degrees.z = bang.y
	return [best, bang, _fist_at(i)]


func _fist_at(i: int) -> Vector3:
	var tt := Transform3D.IDENTITY
	var nn: Node = arms[i]
	while nn != null and nn != fig:
		tt = (nn as Node3D).transform * tt
		nn = nn.get_parent()
	return tt * (hand_local[i] as Vector3)

## Arm i's shoulder (its pivot) in the figure's space.
func _shoulder(i: int) -> Vector3:
	var arm: Node3D = arms[i]
	var pt := Transform3D.IDENTITY
	var n: Node = arm.get_parent()
	while n != null and n != fig:
		pt = (n as Node3D).transform * pt
		n = n.get_parent()
	return pt * arm.position


## Arm i turned at its shoulder (the shortest turn from hanging) so its fist lies on the line through p
## along d, at the point of that line its reach meets nearest p + d * want; returns that point's place
## along the line (from p, in units of d).
func _aim_fist(i: int, p: Vector3, d: Vector3, want: float) -> float:
	var arm: Node3D = arms[i]
	var pt := Transform3D.IDENTITY   # the arm's parent's space to the figure's
	var n: Node = arm.get_parent()
	while n != null and n != fig:
		pt = (n as Node3D).transform * pt
		n = n.get_parent()
	var shoulder: Vector3 = pt * arm.position
	var f: Vector3 = fist_local[i]
	var reach := f.length()
	# |p + d t - shoulder| = reach: t^2 + 2 t (d . q) + |q|^2 - reach^2 = 0, q = p - shoulder
	var q := p - shoulder
	var b := d.dot(q)
	var disc := b * b - (q.length_squared() - reach * reach)
	var t := want
	if disc >= 0.0:
		var r := sqrt(disc)
		var t1 := -b - r
		var t2 := -b + r
		t = t1 if absf(t1 - want) < absf(t2 - want) else t2
	else:
		t = -b   # out of reach: the nearest the line comes
	var target: Vector3 = pt.affine_inverse() * (p + d * t) - arm.position
	arm.basis = Basis(Quaternion(f.normalized(), target.normalized()))
	return t


func _stretch_arms() -> void:
	for arm: Node3D in arms:
		for mi: MeshInstance3D in arm.find_children("*", "MeshInstance3D", true, false) + ([arm] if arm is MeshInstance3D else []):
			var t := Transform3D.IDENTITY   # the mesh's space to the arm's
			var n: Node = mi
			while n != null and n != arm:
				t = (n as Node3D).transform * t
				n = n.get_parent()
			var inv := t.affine_inverse()
			var src := mi.mesh
			var dst := ArrayMesh.new()
			for si in src.get_surface_count():
				var arrays := src.surface_get_arrays(si)
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				for i in verts.size():
					var v := t * verts[i]
					var k := clampf((arm_stretch.y + arm_stretch.z - v.y) / maxf(arm_stretch.z, 0.0001), 0.0, 1.0)
					v.y -= arm_stretch.x * k
					verts[i] = inv * v
				arrays[Mesh.ARRAY_VERTEX] = verts
				dst.add_surface_from_arrays(src.surface_get_primitive_type(si), arrays)
				dst.surface_set_material(si, src.surface_get_material(si))
			# keep the per-surface materials the loader set
			var mats := []
			for si in src.get_surface_count():
				mats.append(mi.get_surface_override_material(si))
			mi.mesh = dst
			for si in mats.size():
				if mats[si] != null:
					mi.set_surface_override_material(si, mats[si])

