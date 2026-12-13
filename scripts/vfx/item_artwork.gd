class_name ItemArtwork
extends RefCounted
## Original, cached illustrations. Family variants change geometry, not just color.

const PALETTES := ["#e6c06a", "#66c6dd", "#de706e", "#ac8dea", "#82bc7a", "#d99758",
	"#99b6dc", "#da91bd", "#b8c590", "#79a6a1", "#c7a17e", "#7e83c5"]
const DESIGNS := {
	"infinity_edge": ["saber", 0, "sun"], "rabadons_deathcap": ["hat", 2, "eye"],
	"trinity_force": ["trinity", 1, "sun"], "kraken_slayer": ["harpoon", 1, "eye"],
	"galeforce": ["crossbow", 4, "wind"], "immortal_shieldbow": ["crossbow", 2, "shield"],
	"divine_sunderer": ["cleaver", 4, "sun"], "goredrinker": ["cleaver", 2, "blood"],
	"stridebreaker": ["axe", 1, "wind"], "duskblade_of_draktharr": ["saber", 3, "moon"],
	"eclipse": ["scimitar", 5, "moon"], "prowlers_claw": ["claw", 0, "eye"],
	"liandrys_anguish": ["mask", 2, "flame"], "ludens_tempest": ["staff", 3, "bolt"],
	"night_harvester": ["scythe", 3, "skull"], "riftmaker": ["staff", 7, "rift"],
	"everfrost": ["ice_staff", 6, "ice"], "hextech_rocketbelt": ["belt", 1, "bolt"],
	"sunfire_aegis": ["armor", 5, "flame"], "frostfire_gauntlet": ["gauntlet", 6, "ice"],
	"turbo_chemtank": ["armor", 4, "vial"], "evenshroud": ["armor", 3, "eye"],
	"crown_of_the_shattered_queen": ["crown", 1, "moon"],
	"locket_of_the_iron_solari": ["medallion", 0, "sun"], "imperial_mandate": ["banner", 2, "crown"],
	"moonstone_renewer": ["pendant", 6, "moon"], "shurelyas_battlesong": ["horn", 4, "wind"],
	"cloak_of_starry_night": ["cloak", 3, "moon"], "cruelty": ["hammer", 2, "skull"],
	"darksteel_talons": ["claw", 10, "blood"], "detonation_orb": ["orb", 7, "rift"],
	"diamond_tipped_spear": ["harpoon", 6, "ice"], "eleisas_miracle": ["chalice", 4, "leaf"],
	"empyrean_promise": ["wing", 0, "sun"], "flesheater": ["cleaver", 7, "blood"],
	"force_of_entropy": ["hammer", 3, "rift"], "fulmination": ["gauntlet", 1, "bolt"],
	"hamstringer": ["crossbow", 2, "blood"], "hemomancers_helm": ["helmet", 7, "blood"],
	"hexbolt_companion": ["gear", 1, "eye"], "kinkou_jitte": ["dagger", 4, "leaf"],
	"lightning_rod": ["coil", 1, "bolt"], "mirage_blade": ["saber", 6, "moon"],
	"moonflair_spellblade": ["saber", 3, "moon"], "puppeteer": ["puppet", 7, "eye"],
	"pyromancers_cloak": ["cloak", 5, "flame"], "reality_fracture": ["egg", 3, "rift"],
	"reverberation": ["gem", 1, "wave"], "sanguine_gift": ["chalice", 2, "blood"],
	"shield_of_molten_stone": ["shield", 5, "flame"], "sword_of_the_divine": ["greatsword", 0, "wing"],
	"twin_mask": ["twin_mask", 6, "eye"], "prismatic_item_anvil": ["anvil", 3, "star"],
	"spiked_bat": ["bat", 7, "blood"], "mejais_fleshraker": ["rake", 7, "blood"],
	"runaans_hurricane": ["crossbow", 0, "three"], "rapid_firecannon": ["cannon", 5, "bolt"],
	"the_collector": ["pistol", 0, "skull"], "serpents_fang": ["fang", 4, "fang"],
	"thornmail": ["armor", 2, "thorn"], "warmogs_armor": ["armor", 4, "leaf"],
	"dead_mans_plate": ["armor", 2, "skull"], "frozen_heart": ["heart", 6, "ice"],
	"bloodthirster": ["saber", 2, "blood"], "guardian_angel": ["wing", 6, "shield"],
	"void_staff": ["staff", 3, "eye"], "rylais_crystal_scepter": ["staff", 6, "star"],
	"archangels_staff": ["wing_staff", 1, "wing"],
	"nashors_tooth": ["fang", 3, "rift"], "giants_belt": ["belt", 2, "shield"],
	"vampiric_scepter": ["staff", 2, "blood"], "dark_seal": ["ring", 3, "eye"],
	"mejais_soulstealer": ["book", 3, "skull"], "pithing_needle": ["dagger", 10, "thorn"],
	"sanguine_treads": ["boots", 2, "blood"], "banshees_veil": ["veil", 3, "shield"],
	"boots": ["boots", 10, "wind"], "boots_of_swiftness": ["boots", 6, "wing"],
	"control_ward": ["eye", 2, "eye"], "rageknife": ["knife", 2, "blood"],
	"silvermere_dawn": ["wave_blade", 6, "wave"], "statikk_shiv": ["electric_dagger", 1, "bolt"],
	"ardent_censer": ["censer", 1, "flame"], "lich_bane": ["rune_blade", 3, "rift"],
	"last_whisper": ["longbow", 0, "thorn"], "umbral_glaive": ["glaive", 3, "moon"],
	"tear_of_the_goddess": ["tear", 1, "ice"],
	"morellonomicon": ["book", 4, "skull"], "shadowflame": ["crown", 5, "flame"],
	"cosmic_drive": ["cloak", 1, "wind"], "demonic_embrace": ["helmet", 3, "eye"],
	"horizon_focus": ["eye", 1, "rift"], "chemtech_putrifier": ["potion", 4, "vial"],
	"wits_end": ["scimitar", 1, "bolt"], "lord_dominiks_regards": ["crossbow", 0, "thorn"],
	"mortal_reminder": ["crossbow", 4, "skull"], "essence_reaver": ["scythe", 6, "moon"],
	"deaths_dance": ["scimitar", 2, "blood"], "maw_of_malmortius": ["greatsword", 6, "fang"],
	"phantom_dancer": ["twin_blade", 1, "wing"], "chempunk_chainsword": ["chainsaw", 4, "thorn"],
	"quicksilver_sash": ["sash", 6, "wave"],
	"stormrazor": ["saber", 6, "bolt"],
	"wooglets_witchcap": ["hat", 3, "ice"], "lord_van_damms_pillager": ["cleaver", 2, "thorn"],
	"timeworn_ancient_coin": ["medallion", 0, "leaf"], "timeworn_nomads_medallion": ["medallion", 2, "sun"],
	"timeworn_talisman_of_ascension": ["medallion", 6, "sun"],
	"timeworn_relic_shield": ["shield", 0, "wave"], "timeworn_targons_brace": ["shield", 1, "sun"],
	"timeworn_face_of_the_mountain": ["shield", 2, "skull"],
	"timeworn_spellthiefs_edge": ["dagger", 3, "ice"], "timeworn_frostfang": ["fang", 6, "ice"],
	"timeworn_frost_queens_claim": ["crown", 6, "ice"], "spellbinder": ["orb", 3, "sun"],
	"hunters_machete": ["cleaver", 10, "leaf"], "hunters_talisman": ["medallion", 4, "fang"],
	"hextech_revolver": ["pistol", 3, "bolt"], "hextech_gunblade": ["pistol", 6, "moon"],
	"hextech_glp_800": ["cannon", 6, "ice"], "frozen_mallet": ["hammer", 6, "ice"],
	"adaptive_helm": ["helmet", 4, "leaf"], "athenes_unholy_grail": ["chalice", 6, "moon"],
}
const MOTIFS := ["gem", "sun", "moon", "bolt", "leaf", "blood", "ice", "eye", "thorn", "wave", "wing", "three"]
static var _textures: Dictionary = {}


static func profile(it: Dictionary) -> Dictionary:
	var id := str(it.get("id", ""))
	var family := ItemGlyphs.glyph_for(it)
	var form: String = str(DESIGNS[id][0]) if DESIGNS.has(id) else family
	var siblings: Array = []
	for key in Game.items:
		var candidate := str(DESIGNS[key][0]) if DESIGNS.has(key) else ItemGlyphs.glyph_for(Game.items[key])
		if _shape_family(candidate) == _shape_family(form):
			siblings.append(key)
	var variant := siblings.find(id)
	if variant < 0:
		variant = 0
	var design: Array = DESIGNS.get(id, [family, variant % PALETTES.size(), MOTIFS[variant % MOTIFS.size()]])
	return {"form": design[0], "color": PALETTES[design[1]], "motif": design[2], "variant": variant}


static func _shape_family(form: String) -> String:
	match form:
		"sword", "greatsword", "saber", "dagger", "scimitar": return "blade"
		"axe", "cleaver", "hammer", "pickaxe", "anvil", "bat", "rake": return "striker"
		"spear", "harpoon", "staff", "wand": return "pole"
		"bow", "crossbow", "cannon", "pistol": return "launcher"
		"belt", "gear", "gauntlet": return "mechanism"
		"shield", "armor", "helmet": return "guard"
		"book", "banner": return "volume"
	return form


static func texture(it: Dictionary) -> Texture2D:
	var key := str(it.get("id", "")) + str(it.get("glyph", "")) + str(it.get("color", "")) + str(Game.items.keys().hash())
	if _textures.has(key):
		return _textures[key]
	var p := profile(it)
	var image := Image.new()
	var error := image.load_svg_from_string(svg(p), 2.0)
	if error != OK:
		push_error("Item illustration failed for %s (%d)" % [it.get("id", ""), error])
		return null
	var result := ImageTexture.create_from_image(image)
	_textures[key] = result
	return result


static func svg(p: Dictionary) -> String:
	var v: int = p.variant
	var color: String = p.color
	var angle: int = [-36, -24, -12, 0, 12, 24, 36][v % 7]
	var metal := "#e0c277" if p.motif in ["sun", "wing", "crown"] else "#b5c9dd"
	var body := _body(str(p.form), v)
	body = '<g transform="translate(48 48) scale(%s %s) translate(-48 -48)">%s</g>' % [0.65 + v % 4 * 0.11, 0.72 + (v / 4) % 4 * 0.09, body]
	var motif := _motif(str(p.motif))
	var jewel_y := 39 if p.form in ["book", "armor", "shield", "cloak", "hat", "belt", "helmet", "mask", "twin_mask"] else 58
	var svg_text := '<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 96 96"><defs>'
	svg_text += '<radialGradient id="bg" cx="30%%" cy="23%%" r="90%%"><stop stop-color="%s"/><stop offset=".42" stop-color="#142331"/><stop offset="1" stop-color="#030810"/></radialGradient>' % color
	svg_text += '<linearGradient id="metal" x1="0" y1="0" x2="1" y2=".8"><stop stop-color="#fbf1d5"/><stop offset=".3" stop-color="%s"/><stop offset=".65" stop-color="#536779"/><stop offset="1" stop-color="#15212c"/></linearGradient>' % metal
	svg_text += '<linearGradient id="enamel" x2=".8" y2="1"><stop stop-color="#fff0df"/><stop offset=".22" stop-color="%s"/><stop offset=".72" stop-color="#253445"/><stop offset="1" stop-color="#090e1b"/></linearGradient>' % color
	svg_text += '<linearGradient id="gold" x2="1" y2="1"><stop stop-color="#fff0b9"/><stop offset=".5" stop-color="#c59449"/><stop offset="1" stop-color="#664020"/></linearGradient></defs>'
	svg_text += '<rect width="96" height="96" fill="url(#bg)"/><ellipse cx="50" cy="84" rx="31" ry="5" fill="#000" opacity=".65"/>'
	svg_text += '<path d="M4 %dQ48 8 92 %dM4 %dQ58 92 91 %d" fill="none" stroke="%s" opacity=".18" stroke-width="2"/>' % [30 + v % 17, 70 - v % 19, 70 - v % 15, 22 + v % 13, color]
	svg_text += '<g transform="rotate(%d 48 48)"><g transform="translate(2 3)" stroke="#000" stroke-width="4" opacity=".6">%s</g><g stroke="#09121d" stroke-width="1.5" stroke-linejoin="round">%s</g>' % [angle, body, body]
	svg_text += '<g transform="translate(48 %d) scale(.65)" fill="none" stroke="%s" stroke-width="1.7" stroke-linejoin="round">%s</g>' % [jewel_y, color, motif]
	svg_text += '</g><path d="M4 23V4H23" fill="none" stroke="#f1dba7" opacity=".35"/><path d="M73 92H92V73" fill="none" stroke="#5c6e87" opacity=".5"/></svg>'
	return svg_text


static func _path(d: String, fill := "metal") -> String:
	return '<path d="%s" fill="url(#%s)"/>' % [d, fill]


static func _body(form: String, v: int) -> String:
	var w := 6 + v % 5 * 2
	var bend := (v % 5 - 2) * 3
	var out := ""
	match form:
		"medallion":
			out = '<path d="M14 8Q48 60 82 8" fill="none" stroke="url(#gold)" stroke-width="4"/><circle cx="48" cy="57" r="28" fill="url(#gold)"/><circle cx="48" cy="57" r="20" fill="url(#enamel)"/>'
			for i in 8:
				out += '<g transform="rotate(%d 48 57)">%s</g>' % [i * 45, _path("M45 27L48 19L51 27Z", "gold")]
		"censer":
			out = '<path d="M48 7L26 48M48 7L69 48M48 7V46" fill="none" stroke="url(#gold)" stroke-width="3"/>'
			out += _path("M17 43H78L69 65L48 79L26 65Z") + _path("M27 48H68L59 61H36Z", "enamel")
			out += '<path d="M39 45Q22 35 42 26Q56 18 38 10M56 40Q75 25 57 13" fill="none" stroke="url(#enamel)" stroke-width="3"/>'
		"rune_blade":
			out = _path("M49 5L77 26L59 31L73 44L52 61H32L41 42L25 28Z", "enamel")
			out += _path("M20 57L49 48L76 63L59 70L51 64V87H40V64L27 68Z", "gold")
			out += '<path d="M49 14L58 27L43 35L57 45" fill="none" stroke="#aaceee" stroke-width="3"/>'
		"longbow":
			out = _path("M19 8Q87 48 19 88L25 76Q64 47 25 20Z", "gold")
			out += '<path d="M22 13L35 48L22 83M10 48H78" fill="none" stroke="url(#enamel)" stroke-width="3"/>'
			out += _path("M72 40L87 48L72 56Z")
		"glaive":
			out = _path("M39 38H47V89H39Z", "gold") + _path("M42 7Q88 22 71 55L53 39L32 53Q53 23 42 7Z", "enamel")
			out += '<path d="M49 17Q70 25 64 37" fill="none" stroke="url(#metal)" stroke-width="3"/>'
		"tear":
			out = _path("M48 3Q46 24 27 43Q1 69 27 86Q53 104 77 83Q96 62 69 34Q55 23 48 3Z", "enamel")
			out += _path("M40 33Q15 63 35 78Q21 56 40 33Z")
			out += '<path d="M49 17Q55 41 67 54" fill="none" stroke="#b8e8ee" stroke-width="3"/>'
		"bolt":
			out = _path("M52 5L16 49H43L31 91L82 37H53L68 5Z", "gold")
			out += _path("M51 20L31 43H49L43 66L67 43H47Z", "enamel")
		"claw":
			out = _path("M22 16L57 11L70 44L47 65L20 46Z", "enamel")
			for i in 3:
				out += _path("M%d 35Q%d 61 %d 87Q%d 72 %d 52Z" % [31 + i * 15, 47 + i * 15, 18 + i * 17, 61 + i * 12, 42 + i * 14])
			out += _path("M21 18L56 13L61 26L24 31Z", "gold")
		"knife", "wave_blade", "electric_dagger":
			if form == "knife":
				out = _path("M61 10Q78 42 56 58L27 61Q48 38 61 10Z", "enamel")
				out += _path("M25 58L47 60L42 87L25 87Z", "gold")
			elif form == "wave_blade":
				out = _path("M38 7Q67 13 61 28Q30 41 64 50L54 65H35Q8 39 47 26Q56 18 38 7Z")
				out += _path("M25 62Q48 51 73 62L64 70H52V88H42V70H30Z", "gold")
			else:
				out = _path("M49 8L68 24L54 32L66 43L51 61H34L44 42L34 32Z")
				out += _path("M25 61H65V69H51V88H40V69H25Z", "gold")
				out += '<path d="M75 12L63 30H75L64 51" stroke="url(#enamel)" stroke-width="4" fill="none"/>'
		"veil":
			out = _path("M23 22Q48 -2 73 22L83 80L64 68L51 90L33 75L14 86Z", "enamel")
			out += _path("M33 22Q48 9 63 22L60 47L48 61L36 47Z")
			out += '<path d="M22 39Q48 62 75 39M23 58Q48 82 75 58" fill="none" stroke="url(#gold)" stroke-width="3"/>'
		"wing_staff":
			out = _path("M45 29H51V88H45Z M48 5L58 22L48 37L38 22Z", "gold")
			out += _path("M40 21L10 9L17 38L33 52L40 43Z M56 21L86 9L79 38L63 52L56 43Z", "metal")
			out += '<path d="M15 17L34 39M20 32L37 43M81 17L62 39M76 32L59 43" stroke="url(#enamel)" stroke-width="3" fill="none"/>'
		"coil":
			out = _path("M44 9H52V88H44Z", "gold")
			for i in 4:
				out += '<ellipse cx="48" cy="%d" rx="%d" ry="7" fill="none" stroke="url(#metal)" stroke-width="5"/>' % [21 + i * 13, 24 - i * 3]
			out += '<path d="M48 5L29 19L38 33L23 47L41 61" stroke="url(#enamel)" stroke-width="3" fill="none"/>'
		"twin_blade", "chainsaw":
			if form == "twin_blade":
				var blade := _body("sword", v)
				out = '<g transform="rotate(-23 48 57) scale(.9)">%s</g><g transform="rotate(23 48 57) translate(9 4) scale(.85)">%s</g>' % [blade, blade]
			else:
				out = _path("M33 11H63V61H33Z", "enamel") + _path("M38 65H58V86H38Z", "gold")
				for i in 6:
					out += _path("M31 %dL20 %dL31 %dM65 %dL76 %dL65 %dZ" % [12 + i * 8, 16 + i * 8, 20 + i * 8, 12 + i * 8, 16 + i * 8, 20 + i * 8])
		"sash":
			out = _path("M17 18Q76 8 77 39L48 49Q28 49 33 66L77 78L62 90L24 76Q5 54 41 36Q61 32 58 25L18 33Z", "enamel")
			out += '<path d="M20 23Q68 15 67 30Q69 39 43 43Q16 48 28 67L69 82" fill="none" stroke="url(#gold)" stroke-width="3"/>'
		"ice_staff":
			out = _path("M44 34H52V88H44Z", "gold")
			for angle in [0, 60, 120, 180, 240, 300]:
				out += '<g transform="rotate(%d 48 29)">%s</g>' % [angle, _path("M45 7H51V32H45M45 19L35 10L31 16L45 28M51 19L61 10L65 16L51 28Z")]
			out += _path("M48 17L60 29L48 42L36 29Z", "enamel")
		"sword", "greatsword", "saber", "dagger", "scimitar", "fang", "star":
			if form == "dagger": w += 3
			if form == "greatsword": w += 8
			var tip := 10 if form != "dagger" else 23
			out = _path("M48 %dL%d 27L%d 59L%d 59L%d 27Z" % [tip, 48 + w + bend, 48 + w, 48 - w, 48 - w + bend])
			if v % 6 == 1:
				out = _path("M48 7L65 28L55 37L65 45L54 60H39L42 36L32 25Z")
			elif v % 6 == 2:
				out = _path("M42 10H54L58 22L49 31L57 41L52 60H40L34 39L43 26Z")
			elif v % 6 == 3:
				out = _path("M48 8Q75 18 61 31Q42 38 58 55L48 63Q23 48 40 33Q55 23 48 8Z", "enamel")
			elif v % 6 == 4:
				out = _path("M43 7L61 17L55 27L63 38L55 45L56 60H39L33 44L41 35L36 23Z")
			elif v % 6 == 5:
				var blade := _path("M48 9L57 23L52 58H44L39 23Z")
				out = '<g transform="rotate(-14 48 60)">%s</g><g transform="rotate(14 48 60)">%s</g>' % [blade, blade]
			if form == "dagger":
				out = '<g transform="translate(0 18) scale(1 .68)">%s</g>' % out
			if form in ["saber", "scimitar", "fang"]:
				out = _path("M%d 8Q%d 27 61 43L54 60L38 58Q%d 43 %d 8Z" % [57 + bend, 82 + bend, 52 + bend, 57 + bend])
			out += _path("M25 58Q48 48 71 58L67 65L51 61L51 80L57 86L48 91L39 86L45 80V61L29 65Z", "gold")
			out += '<path d="M48 23V54M44 69H52M44 74H52M44 79H52" fill="none" stroke="#eef0e1" opacity=".6"/>'
			for i in v / 6 + 1:
				out += '<circle cx="%d" cy="60" r="2.5" fill="url(#enamel)"/>' % (30 + i * 10)
			if v % 3 == 1:
				out += _path("M36 30L31 36L38 40M59 40L68 34L62 47", "enamel")
			if form == "star":
				out = _path("M48 8L58 33L84 48L58 61L48 87L36 61L12 48L36 33Z", "enamel") + _path("M48 25L59 47L48 70L36 47Z")
			if form == "fang":
				out = _path("M26 10Q77 0 77 30Q69 65 25 87Q57 48 45 30Z")
				out += _path("M24 11L53 9L57 24L33 30Z", "gold")
				out += '<path d="M55 28Q66 42 36 70" fill="none" stroke="url(#enamel)" stroke-width="3"/>'
		"axe", "cleaver", "hammer", "pickaxe", "anvil", "bat", "rake", "spiked_bat", "fleshraker":
			out = _path("M43 14H52V82L57 87H38L43 82Z", "gold")
			if form in ["hammer", "anvil"]:
				out += _path("M16 17H77L72 39H22Z")
				out += _path("M26 22H66V32H26Z", "enamel")
			elif form in ["rake", "fleshraker", "bat", "spiked_bat"]:
				out += _path("M36 15H60L62 55L53 66H43L34 55Z", "enamel")
				for i in (3 if form in ["rake", "fleshraker"] else 5):
					out += _path("M%d 31L%d 8L%d 15L%d 45Z" % [27 + i * 9, 23 + i * 11, 31 + i * 11, 37 + i * 6])
			else:
				out += _path("M%d 12Q85 23 77 %dQ64 51 51 36V20Z" % [49 + bend, 42 + v % 4 * 3])
				out += _path("M44 20L21 13L16 35L43 40Z", "enamel")
				out += '<path d="M56 21Q75 23 73 40" fill="none" stroke="#f5ebd9" stroke-width="2"/>'
				if form == "pickaxe":
					out = _path("M43 14H52V82L57 87H38L43 82Z", "gold") + _path("M11 28Q48 -4 86 28L78 35Q48 17 19 35Z")
			out += '<path d="M43 64H52M43 70H52M43 76H52" stroke="#51342c" stroke-width="2"/>'
			if form == "cleaver":
				out = _path("M22 10H72L77 45L58 60H29Z") + _path("M28 59H49L44 87H29Z", "gold")
				out += '<circle cx="%d" cy="23" r="6" fill="#09121d"/><path d="M33 48L67 42" stroke="url(#enamel)" stroke-width="4"/>' % (42 + v % 4 * 5)
		"spear", "harpoon", "staff", "wand":
			out = _path("M44 31H51V85H44Z", "gold")
			out += _path("M48 6L%d 32L48 46L%d 32Z" % [61 + w / 2, 35 - w / 2], "enamel")
			out += _path("M27 19L31 45L45 37M68 19L64 45L51 37Z")
			if form == "harpoon":
				out += _path("M30 28L17 24L27 47L41 42M65 28L80 24L68 47L55 42Z")
			if form == "wand":
				out = _path("M45 31H51V85H45Z", "gold") + _path("M48 7L54 22L71 28L54 34L48 49L42 34L25 28L42 22Z", "enamel")
			if form == "spear":
				out = _path("M45 35H51V88H45Z", "gold") + _path("M48 5L61 36L48 47L35 36Z")
			out += '<path d="M46 47H53M44 59H52M44 68H52M44 77H52" stroke="#eff5cf" opacity=".6"/>'
		"scythe":
			out = _path("M29 23L43 86L50 82L37 24Z", "gold")
			out += _path("M26 23Q70 -3 83 46Q65 22 40 32Z", "enamel")
		"book", "banner":
			out = _path("M21 14L75 11V79L23 84Z", "enamel")
			out += _path("M25 20H70V76H25Z", "gold") + _path("M30 25H65V70H30Z", "enamel")
			out += '<path d="M19 23H28M19 34H28M19 65H28M19 76H28M35 58H60M35 63H57" stroke="#e9dbb7" stroke-width="2"/>'
			out += _path("M22 16H29V82H22Z", "metal")
			if form == "banner":
				out += _path("M18 7H23V92H18Z", "gold")
		"shield", "armor", "helmet":
			out = _path("M18 19L48 9L78 19L73 58L48 86L23 58Z")
			out += _path("M25 25L48 17L71 25L65 55L48 74L31 55Z", "enamel")
			if form == "armor":
				out += _path("M13 16L32 11L37 26L21 37L9 28M83 16L64 11L59 26L75 37L87 28Z")
				out += '<path d="M28 49Q48 62 69 49M30 59Q48 72 66 59" fill="none" stroke="#dde3dc" stroke-width="2"/>'
			elif form == "helmet":
				out += _path("M23 42H72L69 57L49 52L27 57Z", "gold")
				out += '<path d="M33 44H45M52 44H64" stroke="#050915" stroke-width="5"/>'
			for i in 3:
				out += '<circle cx="%d" cy="24" r="2" fill="#fff0c4"/>' % (30 + i * 18)
		"cloak", "hat", "crown":
			out = _path("M38 9L58 12L78 78L53 71L44 86L20 78Z", "enamel")
			out += '<path d="M39 23L29 71M47 30L43 76M55 25L67 69" stroke="#8fa2bf" opacity=".4" stroke-width="2"/>'
			if form == "hat":
				out += _path("M15 66Q49 54 83 69L79 78Q48 87 12 78Z", "enamel")
				out += _path("M36 56L66 58L68 66L32 64Z", "gold")
			if form == "crown":
				out = _path("M15 71L10 26L31 43L46 10L63 43L86 26L81 71Z", "gold")
				out += _path("M16 62H80V74H16Z", "enamel")
				for x in [28, 48, 68]: out += '<circle cx="%d" cy="66" r="4" fill="url(#enamel)"/>' % x
		"boots":
			out = _path("M27 12H%dL55 54L77 64L82 79Q56 89 25 78Z" % (54 + v % 4 * 3), "enamel")
			out += _path("M22 12H60V25H22M25 73L76 65L81 81H25Z")
			out += '<path d="M32 30L51 35M32 39L51 44M33 48L52 53" stroke="#f3d5a1" stroke-width="3"/>'
			if v % 3 == 1: out += _path("M57 34L72 22L68 48L57 56Z", "gold")
			if v % 3 == 2: out += _path("M23 40L13 30L19 64L29 66Z", "gold")
		"bow", "crossbow", "cannon", "pistol":
			out = _path("M20 16Q%d 44 24 81L33 75Q%d 46 29 23Z" % [79 + bend, 64 + bend], "enamel")
			out += '<path d="M24 19L32 46L27 78M17 47H81" fill="none" stroke="#f0d59c" stroke-width="2"/>'
			out += _path("M74 40L87 47L74 54Z")
			if form in ["cannon", "pistol"]:
				out = _path("M16 27H77L87 43L79 55H45L38 80H25L28 48H17Z")
				out += _path("M26 29H77V44H26Z", "gold")
				out += '<circle cx="75" cy="42" r="8" fill="#0a1020"/><circle cx="75" cy="42" r="4" fill="url(#enamel)"/>'
			if form == "crossbow": out += _path("M41 27H51V83H41Z", "gold")
		"mask", "twin_mask", "puppet":
			var face := _path("M23 15Q48 4 73 15L68 58L48 82L28 58Z", "enamel")
			face += '<path d="M30 32L43 38L32 43M66 32L53 38L64 43M36 60L48 64L60 60" fill="none" stroke="#060b16" stroke-width="4"/>'
			face += _path("M46 38L41 54H55Z", "metal")
			out = face
			if form == "twin_mask":
				out = '<g transform="translate(-3 8) scale(.75)">%s</g><g transform="translate(33 -2) scale(.7)">%s</g>' % [face, face]
			if form == "puppet":
				out = '<path d="M16 13H80M24 13L32 44M72 13L63 44M48 13V78" stroke="url(#gold)" stroke-width="2"/><g transform="translate(17 22) scale(.65)">%s</g>' % face
		"wing":
			out = _path("M19 81Q9 45 30 24Q57 7 84 13L70 29L79 31L61 46L69 49L49 61L55 68L34 72L30 85Z")
			out += '<path d="M24 73Q32 39 71 19M30 56L56 30M35 64L65 47" fill="none" stroke="url(#enamel)" stroke-width="3"/>'
		"belt", "gear", "gauntlet":
			out = _path("M16 27H80V72H16Z", "enamel")
			out += _path("M30 22H65V77H30Z")
			out += _path("M37 30H58V68H37Z", "enamel")
			for i in 4:
				out += _path("M%d 12H%dV33H%dZ" % [20 + i * 15, 30 + i * 15, 20 + i * 15], "gold")
			if form == "gear":
				out += '<circle cx="48" cy="46" r="21" fill="url(#metal)"/><circle cx="48" cy="46" r="12" fill="url(#enamel)"/>'
		"trinity":
			for angle in [0, 120, 240]:
				out += '<g transform="rotate(%d 48 48)">%s</g>' % [angle, _path("M46 10L56 37L49 51L38 41Z", "enamel")]
			out += '<circle cx="48" cy="48" r="10" fill="url(#gold)"/>'
		"potion", "chalice", "horn":
			out = _path("M35 12H59V31Q77 44 74 66Q70 85 48 85Q25 85 22 66Q19 44 35 31Z")
			out += _path("M27 52Q48 62 69 52V67Q66 79 48 79Q30 79 27 67Z", "enamel")
			out += _path("M31 11H63V23H31Z", "gold")
			if form == "chalice":
				out = _path("M18 15H78L69 46L53 58V76L68 84H28L43 76V58L27 46Z", "gold") + _path("M27 21H69L61 42L48 49L35 42Z", "enamel")
			if form == "horn":
				out = _path("M17 19Q82 21 79 79L60 85Q65 38 17 35Z", "gold")
				out += _path("M13 13H25V40H13Z", "enamel")
		"hourglass", "stopwatch":
			out = _path("M23 14H73V22H23M23 74H73V83H23M26 22H32V74H26M64 22H70V74H64Z", "gold")
			out += _path("M32 23H64L49 48L64 73H32L47 48Z")
			out += _path("M38 29H58L48 45ZM48 53L58 69H38Z", "enamel")
			if form == "stopwatch":
				out = '<circle cx="48" cy="52" r="29" fill="url(#gold)"/><circle cx="48" cy="52" r="23" fill="url(#enamel)"/>'
				out += '<path d="M48 52L48 33M48 52L61 59M35 17H61M42 17V23H54V17" stroke="#f4ddb0" stroke-width="4" fill="none"/>'
		"heart":
			out = _path("M48 27Q21 3 13 29Q4 51 48 85Q92 51 83 29Q75 3 48 27Z", "enamel")
			out += '<path d="M48 28V78M22 29L39 42L21 50M74 29L57 42L75 50" fill="none" stroke="url(#gold)" stroke-width="3"/>'
		"eye":
			out = _path("M8 47Q48 3 88 47Q48 91 8 47Z")
			out += '<ellipse cx="48" cy="47" rx="20" ry="23" fill="url(#enamel)"/><ellipse cx="48" cy="47" rx="6" ry="18" fill="#061020"/>'
		"ring":
			out = '<ellipse cx="48" cy="56" rx="27" ry="28" fill="none" stroke="url(#gold)" stroke-width="10"/>'
			out += _path("M48 9L63 26L48 42L33 26Z", "enamel")
		"rune":
			out = _path("M48 9L79 27V68L48 87L17 68V27Z") + _path("M48 19L69 33V61L48 76L27 61V33Z", "enamel")
			out += '<path d="M32 30H64M32 64H64M21 39V55M75 39V55" stroke="#ead1a0" stroke-width="2"/>'
		"flame":
			out = _path("M49 5Q48 33 67 22Q89 60 69 77Q48 94 26 76Q5 54 25 27Q21 50 40 42Q54 29 49 5Z", "enamel")
			out += _path("M49 42Q71 62 49 80Q28 65 49 42Z", "gold")
		"chain", "whip":
			if form == "chain":
				for i in 5:
					out += '<ellipse cx="%d" cy="%d" rx="12" ry="15" transform="rotate(-35 %d %d)" fill="none" stroke="url(#metal)" stroke-width="5"/>' % [24 + i * 12, 19 + i * 14, 24 + i * 12, 19 + i * 14]
			else:
				out = '<path d="M26 76Q70 85 71 44Q62 18 35 25Q28 35 55 34" fill="none" stroke="url(#enamel)" stroke-width="7"/>'
				out += _path("M17 68L30 72L25 87L12 82Z", "gold")
		"snowflake":
			for angle in [0, 60, 120, 180, 240, 300]:
				out += '<g transform="rotate(%d 48 48)">%s</g>' % [angle, _path("M45 8H51V49H45M45 24L33 13L29 19L45 36M51 24L63 13L67 19L51 36Z", "metal")]
		"gem", "crystal":
			out = _path("M48 9L75 30L69 64L48 86L26 65L20 30Z", "enamel")
			out += _path("M48 9L48 47L20 30Z") + _path("M48 47L69 64L48 86Z")
			out += '<path d="M20 30L48 47L75 30M48 47L26 65M48 9V47" fill="none" stroke="#d7e5f3" stroke-width="2"/>'
			if form == "crystal":
				out = _path("M48 8L65 24L61 67L48 89L32 67L27 24Z", "enamel")
				out += _path("M48 8L48 52L27 24Z") + '<path d="M48 52L48 89M27 24L48 52L65 24" fill="none" stroke="#f3e5d7" stroke-width="2"/>'
		"egg", "drop", "bead":
			out = _path("M48 7Q88 43 73 73Q49 99 24 73Q8 43 48 7Z", "enamel")
			out += '<path d="M49 17L42 36L56 49L35 65L43 79" fill="none" stroke="#dfd8f9" stroke-width="3"/>'
			if form == "drop":
				out = _path("M48 8Q49 33 66 47Q85 73 58 85Q20 97 22 64Q26 44 48 8Z", "enamel")
				out += '<path d="M35 54Q27 69 41 77" fill="none" stroke="#dfe8eb" stroke-width="3"/>'
			if form == "bead":
				out = '<path d="M29 47Q15 4 58 15Q79 28 63 45" fill="none" stroke="url(#gold)" stroke-width="4"/>'
				out += '<circle cx="48" cy="61" r="24" fill="url(#enamel)"/><circle cx="41" cy="51" r="6" fill="#dae2f1"/>'
		"orb":
			out = '<circle cx="48" cy="48" r="32" fill="url(#enamel)"/><ellipse cx="48" cy="48" rx="40" ry="14" transform="rotate(-35 48 48)" stroke="url(#gold)" fill="none" stroke-width="3"/>'
			out += '<circle cx="36" cy="34" r="9" fill="#e6daf4" opacity=".6"/>'
		"pendant":
			out = '<path d="M16 9Q48 49 80 9M18 8Q47 53 78 8" fill="none" stroke="url(#gold)" stroke-width="3"/>'
			out += _path("M48 36L70 56L48 87L26 56Z", "gold") + _path("M48 44L61 57L48 76L35 57Z", "enamel")
		_:
			out = _path("M48 8L%d 28L75 60L48 87L21 60L%d 28Z" % [61 + v % 7, 35 - v % 7], "enamel")
			out += _path("M48 8L48 51L21 60L35 28Z", "metal")
			out += '<path d="M35 28L48 51L61 28M48 51V87M48 51L75 60" fill="none" stroke="#f8e7d0" opacity=".6"/>'
	return out


static func _motif(kind: String) -> String:
	var paths := {
		"gem": "M0 -12L10 0L0 12L-10 0ZM0 -12V12M-10 0H10",
		"sun": "M-7 0A7 7 0 1 0 7 0A7 7 0 1 0 -7 0M0 -16V-11M0 11V16M-16 0H-11M11 0H16M-12 -12L-8 -8M8 8L12 12",
		"moon": "M5 -14Q-16 -10 -10 6Q-2 18 13 7Q-8 11 5 -14Z",
		"bolt": "M4 -15L-10 2H0L-3 16L12 -3H3Z",
		"leaf": "M-11 12Q-17 -9 13 -14Q19 12 -11 12ZM-11 12L10 -9",
		"blood": "M0 -15Q-19 4 -9 12Q0 20 9 12Q19 4 0 -15Z",
		"ice": "M0 -15V15M-13 -8L13 8M-13 8L13 -8M0 -9L5 -13M0 9L-5 13",
		"eye": "M-16 0Q0 -20 16 0Q0 20 -16 0ZM-4 0A4 4 0 1 0 4 0A4 4 0 1 0 -4 0",
		"thorn": "M-12 12L12 -12M-7 7L-13 -4L-2 2M3 -3L-1 -14L8 -8",
		"wave": "M-16 -6Q-8 -16 0 -6T16 -6M-16 4Q-8 -6 0 4T16 4M-16 14Q-8 4 0 14T16 14",
		"wing": "M-12 14Q-17 -10 13 -14L8 -4L14 -3L5 4L10 8L-3 12Z",
		"three": "M-10 12L-6 -12M-2 12L2 -12M6 12L10 -12",
		"rift": "M-11 -14L3 -5L-3 3L12 15M-5 -14L10 -5L4 3L16 11",
		"skull": "M-11 7Q-18 -14 0 -14Q18 -14 11 7L7 7V15H-7V7ZM-7 -2H-2M2 -2H7M-3 7H3",
		"flame": "M0 -16Q5 -3 10 -7Q20 14 0 16Q-19 12 -9 -6Q-9 8 0 5Q7 1 0 -16Z",
		"wind": "M-16 -8H6Q18 -8 10 -16M-16 0H16M-16 8H8Q18 8 10 16",
		"shield": "M-12 -11H12V3L0 16L-12 3ZM0 -6V9",
		"fang": "M-10 -13Q-1 -3 -5 14Q9 4 11 -13Z",
		"vial": "M-4 -14H4V-5L11 8Q12 15 0 15Q-12 15 -11 8L-4 -5ZM-7 5H7",
		"crown": "M-14 10L-16 -8L-6 -2L0 -15L6 -2L16 -8L14 10Z",
	}
	return '<path d="%s"/>' % paths.get(kind, paths.gem)
