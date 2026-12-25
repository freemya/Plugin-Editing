-- Azeroth Survivors' graphics tabs in the Video window, Atmosphere and Screen & Effects, in the
-- game. The hero menu builds the same tabs from its own file (`assets/ui/survivors/
-- SurvivorsGraphics.lua`): the tabs, sliders and defaults are the same in both (each default the
-- azs* CVar's own, `cvars/table.rs`), and the azs* CVars they write are the same settings. They
-- are two files because each carries what only its VM does: this one hands its slider look to the
-- Interface window (AZS_SkinSlider, Settings.lua); the hero menu's hands it to the voice window and
-- takes the rows a browser page cannot use off its Video and Sound windows.

-- The Video window's own tabs: the world's mood over the stock lighting and the screen's own
-- effects (the azs* CVars). A control writes its CVar as it moves, so the world shows the change
-- behind the window; Cancel puts back the values the window opened with.
-- Texts in the interface language (Locale.lua, the hero menu's SurvivorsLocale.lua).
local L = AZS_L or setmetatable({}, { __index = function(_, k) return k end });
local function Percent(v)
	return string.format("%d%%", math.floor(v * 100 + 0.5));
end
local function Times(v)
	return string.format("x%.1f", v);
end
local function Cast(v)
	if v < -0.025 then
		return string.format(L["Warm %s"], Percent(-v));
	elseif v > 0.025 then
		return string.format(L["Cold %s"], Percent(v));
	end
	return L["Neutral"];
end
local function Hour(v)
	if v < 0 then
		return L["Server"];
	end
	local h = math.floor(v);
	return string.format("%02d:%02d", h, math.floor((v - h) * 60 + 0.5));
end
local function Yards(v)
	return string.format(L["%.1f yd"], v);
end
-- A quality slider's steps by name: the value rounded, 0 or 1 the first entry.
local function Named(names, first)
	return function(v)
		return names[math.floor(v + 0.5) - first + 1] or tostring(v);
	end
end
local WaterLevel = Named({ L["Classic"], L["Basic"], L["Full"], L["High"], L["Forever"] }, 0);
local CombatFxLevel = Named({ L["Off"], L["Low"], L["Medium"], L["Full"], L["Auto"] }, 0);
local VolumetricLevel = Named({ L["Low"], L["Medium"], L["High"] }, 1);

-- The shader packs (`azsShaderPack`, docs/plans/PLAN-GFX.md "Shader packs"): one pick sets every effect
-- of a look together. Each driven CVar has its default (cvars/table.rs, the Gloomy look) and the
-- pack's value at full Intensity (`azsShaderIntensity`); Intensity blends between the two, a level
-- rounds and a switch turns on past half. Off puts every driven CVar back to its default. The
-- single sliders show the result and can still be tuned by hand afterwards.
local SHADER_DRIVEN = {
	{ "azsInk", 0 }, { "azsPaint", 0 }, { "azsComic", 0 },
	{ "azsSoftParticles", 0 }, { "azsHeatShimmer", 0 }, { "azsGroundDetail", 0 },
	{ "azsPixelLights", 0, "switch" },
	{ "azsAO", 0 }, { "azsAORadius", 1 }, { "azsGodRays", 0 }, { "azsVolumetric", 0 },
	{ "azsCloudShadows", 0 }, { "azsWaterQuality", 0, "level" }, { "azsShadowSoftness", 0.5 },
	{ "azsVibrance", 0 }, { "azsSpellBloom", 0.5 }, { "azsHighlightRolloff", 0.6 },
	{ "azsSplitTone", 0.35 }, { "azsSharpen", 0.5 },
};
local SHADER_PACKS = {
	-- Comic: thin black ink lines, the textures left sharp (no paint), the light in soft steps and
	-- saturated colours, over crisp spells.
	[1] = { azsInk = 1, azsPaint = 0, azsComic = 0.8, azsSoftParticles = 1, azsHeatShimmer = 0.5,
		azsPixelLights = 1, azsGroundDetail = 0.5, azsVibrance = 0.45, azsSplitTone = 0.2, azsSharpen = 0.3 },
	-- Realistic: depth and light. Ambient occlusion, sun shafts, cloud shadows, full water, soft
	-- real shadows, per-pixel light, detailed ground and a soft highlight shoulder. No volumetric
	-- fog and the default split tone: both sank the distance into a dark blue wall.
	[2] = { azsAO = 0.45, azsAORadius = 1.4, azsGodRays = 0.45, azsCloudShadows = 0.5,
		azsWaterQuality = 2, azsShadowSoftness = 0.75, azsPixelLights = 1, azsGroundDetail = 1,
		azsSoftParticles = 1, azsHeatShimmer = 0.8, azsVibrance = 0.25, azsHighlightRolloff = 0.85,
		azsSharpen = 0.35 },
};
-- Set further down, once the window's widgets and its Cancel record exist.
local ApplyShaderPack;

-- Each tab: its frame, title, the two column heads, the sliders (`col` 1 or 2, top to bottom in
-- table order) and the live boxes, each under its column's last slider.
local GRAPHICS_TABS = {
	{
		frame = "AZSVideoAtmospherePanel",
		title = L["Atmosphere"],
		heads = { L["Light"], L["Fog and Glow"] },
		rows = {
			{ col = 1, cvar = "azsTimeOfDay", label = L["Time of Day"], low = -1, high = 23.5, step = 0.5, default = "-1", fmt = Hour,
				tip = L["Holds the world at this hour, for example 22:00 for night. All the way left follows the server's clock."] },
			{ col = 1, cvar = "azsDarkness", label = L["Darkness"], low = 0, high = 0.8, step = 0.05, default = "0.2", fmt = Percent,
				tip = L["Dims the whole world: sun, ambient light, sky and clouds."] },
			{ col = 1, cvar = "azsNightDarkness", label = L["Night Darkness"], low = 0, high = 0.8, step = 0.05, default = "0.15", fmt = Percent,
				tip = L["Dims the world further at night, fading in at dusk and out at dawn."] },
			{ col = 1, cvar = "azsTint", label = L["Color"], low = -1, high = 1, step = 0.1, default = "0.3", fmt = Cast,
				tip = L["Casts the light warm (amber) or cold (blue)."] },
			{ col = 2, cvar = "azsFog", label = L["Fog"], low = 1, high = 10, step = 0.5, default = "6.5", fmt = Times,
				tip = L["Pulls the fog in. x1 is the zone's own fog; higher hides the distance in haze."] },
			{ col = 2, cvar = "azsGroundFog", label = L["Ground Mist"], low = 0, high = 1, step = 0.05, default = "0.6", fmt = Percent,
				tip = L["Low mist over the ground in the distance: hollows haze over while treetops and roofs stand out."] },
			{ col = 2, cvar = "azsGlow", label = L["Glow"], low = 0, high = 3, step = 0.1, default = "1.5", fmt = Percent,
				tip = L["How strongly lamps, windows, the sky and spells glow."] },
			{ col = 2, cvar = "azsWorldRim", label = L["Ghostly Plants"], low = 0, high = 1, step = 0.05, default = "0.05", fmt = Percent,
				tip = L["A pale, ghostly edge on grass, plants and trees. Off by default; eerie at night."] },
		},
		boxes = {
			{ col = 2, cvar = "azsFogView", default = "1", label = L["Shorter View in Fog"],
				tip = L["Stops drawing the world where the fog already hides it. Raises the frame rate; turn it off only if you lower the fog."] },
			{ col = 2, cvar = "azsEventEffects", default = "1", label = L["Event Effects"],
				tip = L["Shows weather effects from in-game events. Turn off to see the zone's usual weather."] },
		},
	},
	{
		frame = "AZSVideoScreenPanel",
		title = L["Screen & Effects"],
		heads = { L["Effects"], L["Screen"] },
		rows = {
			{ col = 1, cvar = "azsCombatFxLimit", label = L["Spell Effects"], low = 0, high = 4, step = 1, default = "5", fmt = CombatFxLevel,
				values = { [0] = 4, 3, 2, 0, 5 }, tip = L["Controls projectile, hit and ground particle effects from you and your allies. Auto adjusts the limit based on your frame rate."] },
			{ col = 1, cvar = "azsSpellLight", label = L["Spell Light"], low = 0, high = 2, step = 0.1, default = "0.1", fmt = Percent,
				tip = L["How brightly fire, frost, arcane and other magic light the ground and enemies around it."] },
			{ col = 1, cvar = "azsRimLight", label = L["Enemy Outline"], low = 0, high = 1, step = 0.05, default = "0.5", fmt = Percent,
				tip = L["A red edge on enemies, so they stay easy to see in darkness and fog."] },
			{ col = 1, cvar = "azsSelfRim", label = L["Your Outline"], low = 0, high = 1, step = 0.05, default = "0.1", fmt = Percent,
				tip = L["A soft white edge on your own hero, so you never lose yourself in a crowd."] },
			{ col = 1, cvar = "azsChestRim", label = L["Chest Outline"], low = 0, high = 1, step = 0.05, default = "0.4", fmt = Percent,
				tip = L["A gold edge on chests, so loot stands out in darkness and fog."] },
			{ col = 1, cvar = "azsMotes", label = L["Fireflies"], low = 0, high = 2, step = 0.1, default = "0.7", fmt = Percent,
				tip = L["Glowing motes drifting in the air around you, brightest at night."] },
			{ col = 1, cvar = "azsBossMood", label = L["Boss Atmosphere"], low = 0, high = 1, step = 0.05, default = "0.8", fmt = Percent,
				tip = L["While a boss is up the world turns darker, redder and foggier."] },
			{ col = 2, cvar = "azsVignette", label = L["Vignette"], low = 0, high = 1, step = 0.05, default = "0.35", fmt = Percent,
				tip = L["Darkens the edges of the screen, drawing the eye to the middle."] },
			{ col = 2, cvar = "azsContrast", label = L["Contrast"], low = 0.5, high = 1.5, step = 0.05, default = "1.15", fmt = Percent,
				tip = L["100% is the picture as drawn."] },
			{ col = 2, cvar = "azsSaturation", label = L["Saturation"], low = 0, high = 2, step = 0.05, default = "0.8", fmt = Percent,
				tip = L["The colour's strength. 100% is as drawn, 0% black and white."] },
			{ col = 2, cvar = "azsSharpen", label = L["Sharpen"], low = 0, high = 1, step = 0.05, default = "0.5", fmt = Percent,
				tip = L["Crisps edges the fog and the scaling soften."] },
		},
		boxes = {
			{ col = 2, cvar = "azsLightning", default = "1", label = L["Lightning in Storms"],
				tip = L["Storms flash the sky now and then."] },
			{ col = 2, cvar = "azsLowHealth", default = "1", label = L["Low Health Warning"],
				tip = L["The screen's edge pulses red while your health is low."] },
		},
	},
	{
		frame = "AZSVideoLightPanel",
		title = L["Light & Shadow"],
		heads = { L["Shadows"], L["Light and Color"] },
		rows = {
			{ col = 1, cvar = "azsShadowSkew", needsOff = "extShadowQuality", label = L["Shadow Length"], low = 0, high = 1, step = 0.05, default = "0.6", fmt = Percent,
				tip = L["How far the soft round shadows reach away from the sun. Only with Shadow Quality off; real shadows follow the sun by themselves."] },
			{ col = 1, cvar = "azsShadowDarkness", label = L["Shadow Darkness"], low = 0, high = 1, step = 0.05, default = "0.65", fmt = Percent,
				tip = L["How dark shadows are: the soft round shadows, and the real shadows with Shadow Quality on."] },
			{ col = 2, cvar = "azsHeroLight", label = L["Hero Light"], low = 0, high = 2, step = 0.1, default = "0.6", fmt = Percent,
				tip = L["A soft warm light above your hero that lights the ground and the enemies around you."] },
			{ col = 2, cvar = "azsMissileLight", label = L["Projectile Light"], low = 0, high = 2, step = 0.1, default = "1", fmt = Percent,
				tip = L["How brightly magic projectiles light the ground on their way."] },
			{ col = 2, cvar = "azsSpellBloom", label = L["Spell Glow"], low = 0, high = 1, step = 0.05, default = "0.5", fmt = Percent,
				tip = L["Spells brighter than white glow softly around them and burn white at their core instead of clipping flat. 0% is the classic look."] },
			{ col = 2, cvar = "azsHighlightRolloff", label = L["Soft Highlights"], low = 0, high = 1, step = 0.05, default = "0.6", fmt = Percent,
				tip = L["Bright spots fade softly into white instead of clipping flat."] },
			{ col = 2, cvar = "azsSplitTone", label = L["Color Grade"], low = 0, high = 1, step = 0.05, default = "0.35", fmt = Percent,
				tip = L["Cools the shadows and warms the highlights, like a film."] },
		},
		boxes = {
			{ col = 1, cvar = "azsSoftShadows", needsOff = "extShadowQuality", default = "1", label = L["Soft Shadows"],
				tip = L["Soft shadows that lean away from the sun (with Shadow Quality off). Off: the classic round disc and the classic shadow darkness."] },
		},
	},
	{
		frame = "AZSVideoPerformancePanel",
		title = L["Performance"],
		heads = { L["World Resolution"], L["Rendering"] },
		rows = {
			{ col = 1, cvar = "renderScale", label = L["World Resolution"], low = 0.25, high = 4, step = 0.05, midpoint = 1, default = "1", fmt = Percent,
				tip = L["The world's resolution. Automatic resolution uses this as its upper limit."] },
			{ col = 1, cvar = "azsDynamicMinScale", needs = "azsDynamicResolution", label = L["Minimum Resolution"], low = 0.25, high = 1, step = 0.05, default = "0.7", fmt = Percent,
				tip = L["How far automatic resolution may reduce the world's detail to keep up."] },
			{ col = 1, cvar = "azsDynamicTargetFps", needs = "azsDynamicResolution", label = L["Target FPS"], low = 30, high = 240, step = 10, default = "60", fmt = function(v) return string.format("%d", v) end,
				tip = L["The frame rate automatic resolution aims for when the graphics card is busy."] },
		},
		dropdowns = {
			{ col = 2, id = "upsampling", label = L["World Upscaling"], options = {
				{ text = L["Bilinear"] },
				{ cvar = "azsDlssUpscaling", text = L["NVIDIA DLSS"], windows = true, backend = "vulkan",
					tip = L["Requires a supported NVIDIA GPU, Vulkan and a client restart. Runs below 100% World Resolution and pauses during Frame Generation."] },
				{ cvar = "azsXessUpscaling", text = L["Intel XeSS"], windows = true, backend = "vulkan",
					tip = L["Requires the XeSS runtime, Vulkan and a client restart. Runs below 100% World Resolution and pauses during Frame Generation."] },
				{ cvar = "azsFsr31Upscaling", text = L["AMD FSR 3.1"], windows = true, backend = "vulkan",
					tip = L["Requires a supported Vulkan device. Runs below 100% World Resolution and pauses during Frame Generation."] },
				{ cvar = "azsTemporalUpscaling", text = L["Temporal Upscaling"],
					tip = L["Runs below 100% World Resolution and pauses during Frame Generation."] },
				{ cvar = "azsBicubicUpscaling", text = L["Bicubic World Upscaling"] },
			} },
			{ col = 2, id = "latency", label = L["Latency Mode"], desktop = true, options = {
				{ text = L["Off"] },
				{ cvar = "azsLowLatency", text = L["Low Latency"] },
				{ cvar = "gxFixLag", text = L["Reduce Input Lag"], savedOnly = true },
				{ cvar = "azsReflex", value = "1", text = L["NVIDIA Reflex"], driver = "reflex",
					tip = L["Requires a supported NVIDIA GPU and DirectX 12."] },
				{ cvar = "azsReflex", value = "2", text = L["NVIDIA Reflex + Boost"], driver = "reflex", savedOnly = true,
					tip = L["Requests higher GPU clocks on supported NVIDIA DirectX 12 devices."] },
				{ cvar = "azsXell", text = L["Intel XeLL"], driver = "xell",
					tip = L["Requires the XeLL runtime and a supported Intel DirectX 12 device."] },
			} },
		},
		boxes = {
			{ col = 1, cvar = "azsDynamicResolution", default = "0", label = L["Automatic World Resolution"],
				tip = L["Adjusts world resolution using GPU timing on supported graphics cards. The interface stays sharp."] },
			{ col = 2, cvar = "azsAnimationLod", default = "1", label = L["Distance Animation LOD"],
				tip = L["Updates distant characters' poses less often to reduce CPU load in large crowds."] },
		},
	},
	{
		frame = "AZSVideoAdvancedLightPanel",
		title = L["Advanced Lighting"],
		heads = { L["Depth, Water and Sky"], L["Fog"] },
		rows = {
			{ col = 1, cvar = "azsAO", label = L["Ambient Occlusion"], low = 0, high = 1, step = 0.05, default = "0", fmt = Percent,
				tip = L["Darkens creases, corners and the ground around feet and walls, for depth. Costs about 0.5 ms a frame; 0% turns it off."] },
			{ col = 1, cvar = "azsAORadius", label = L["Occlusion Radius"], low = 0.5, high = 3, step = 0.1, default = "1", fmt = Yards,
				tip = L["How far around each spot the occlusion reaches. Wider is softer and broader."] },
			{ col = 1, cvar = "azsWaterQuality", label = L["Water Quality"], low = 0, high = 4, step = 1, default = "0", fmt = WaterLevel,
				tip = L["Classic is the game's own water. Basic adds depth colour, shore foam and waves; Full adds reflections and refraction; High adds the finest detail; Forever is WoW Forever's water, with rolling ocean waves, its foam and flowing rivers, and costs the most."] },
			{ col = 1, cvar = "azsCloudShadows", label = L["Cloud Shadows"], low = 0, high = 1, step = 0.05, default = "0", fmt = Percent,
				tip = L["Shadows of passing clouds drifting over the ground with the wind. Costs nothing."] },
			{ col = 2, cvar = "azsFogLayer", desktop = true, needs = "azsFogForever", label = L["Fog Layer"], low = 0, high = 1, step = 0.05, default = "0.35", fmt = Percent,
				tip = L["A glowing layer of fog over the ground with a clear top edge, like the fog banks and the night haze of WoW Forever. Works while Forever Fog is on."] },
			{ col = 2, cvar = "azsFogLayerHeight", desktop = true, needs = "azsFogForever", label = L["Layer Height"], low = 1, high = 40, step = 1, default = "4", fmt = Yards,
				tip = L["How high the fog layer reaches over the ground. Low, it is a sheet of mist you stand over; high, you walk in the fog."] },
			{ col = 2, cvar = "azsFogGlow", desktop = true, needs = "azsFogForever", label = L["Fog Glow"], low = 0, high = 3, step = 0.1, default = "1", fmt = Percent,
				tip = L["How brightly the fog layer shines. At 100% it takes the zone's own fog and ambient light as they are."] },
			{ col = 2, cvar = "azsFogSunGlow", desktop = true, needs = "azsFogForever", label = L["Sun Glow"], low = 0, high = 3, step = 0.1, default = "1", fmt = Percent,
				tip = L["How strongly the sun or the moon lights the fog layer: a bright haze toward the light. 0% leaves only the zone's own fog and ambient light."] },
			{ col = 2, cvar = "azsVolumetric", desktop = true, needs = "extShadowQuality", label = L["Volumetric Fog"], low = 0, high = 1, step = 0.05, default = "0", fmt = Percent,
				tip = L["Mist banks and sunbeams in the fog near the camera, lit by the sun through its shadows. Needs shadows on; costs about 1 ms a frame; 0% turns it off."] },
			{ col = 2, cvar = "azsVolumetricQuality", desktop = true, needs = "azsVolumetric", label = L["Volumetric Quality"], low = 1, high = 3, step = 1, default = "1", fmt = VolumetricLevel,
				tip = L["How finely the volumetric fog is sampled. High has the smoothest sunbeams and costs the most; it only matters while Volumetric Fog is above 0%."] },
		},
		boxes = {
			{ col = 2, top = true, desktop = true, cvar = "azsFogForever", default = "0", label = L["Forever Fog"],
				tip = L["Switches between the game's own fog (off) and the Forever fog layer (on), whose sliders are below. Takes hold at once."] },
		},
	},
	{
		-- docs/plans/PLAN-GFX.md, "Art style": a comic, painted look and finer effects, every one off by
		-- default.
		frame = "AZSVideoArtStylePanel",
		title = L["Art Style"],
		heads = { L["Comic Look"], L["Detail"] },
		dropdowns = {
			{ col = 1, id = "shaderpack", top = true, label = L["Shader"],
				onSelect = function() ApplyShaderPack(); end, options = {
				{ text = L["Off"], tip = L["Every effect a shader pack sets goes back to its default."] },
				{ cvar = "azsShaderPack", value = "1", text = L["Comic"],
					tip = L["Inked outlines, sharp textures and comic light, with crisp spells."] },
				{ cvar = "azsShaderPack", value = "2", text = L["Realistic"],
					tip = L["Depth and light: ambient occlusion, sun shafts, cloud shadows, full water, soft shadows, per-pixel light and detailed ground. Costs the most frames."] },
			} },
		},
		rows = {
			{ col = 1, cvar = "azsShaderIntensity", needs = "azsShaderPack", label = L["Intensity"], low = 0, high = 1, step = 0.05, default = "1", fmt = Percent,
				onChange = function() if GetCVar("azsShaderPack") ~= "0" then ApplyShaderPack(); end end,
				tip = L["How strongly the chosen shader pack applies: 0% is the game's own look, 100% the full pack."] },
			{ col = 1, cvar = "azsInk", label = L["Ink Outlines"], low = 0, high = 1, step = 0.05, default = "0", fmt = Percent,
				tip = L["Dark comic-book lines along the edges of heroes, enemies, trees and buildings. Spells and water draw over them."] },
			{ col = 1, cvar = "azsPaint", label = L["Painted Look"], low = 0, high = 1, step = 0.05, default = "0", fmt = Percent,
				tip = L["Smooths the textures into soft brush strokes, like a painting, and keeps the edges sharp. Costs about 1 ms a frame at full strength."] },
			{ col = 1, cvar = "azsComic", label = L["Comic Shading"], low = 0, high = 1, step = 0.05, default = "0", fmt = Percent,
				tip = L["Light falls in soft bands, shapes stand out from their surroundings and shadows keep their colour, like a coloured comic."] },
			{ col = 2, cvar = "azsSoftParticles", label = L["Soft Particles"], low = 0, high = 1, step = 0.05, default = "0", fmt = Percent,
				tip = L["Spell effects fade softly where they touch the ground and models instead of ending on a hard line."] },
			{ col = 2, cvar = "azsHeatShimmer", label = L["Heat Shimmer"], low = 0, high = 1, step = 0.05, default = "0", fmt = Percent,
				tip = L["The air shimmers behind fire spells."] },
			{ col = 2, cvar = "azsGroundDetail", label = L["Ground Detail"], low = 0, high = 1, step = 0.05, default = "0", fmt = Percent,
				tip = L["The ground's textures stop repeating, grass grows between the stones and the ground catches the light in fine relief."] },
		},
		boxes = {
			{ col = 2, cvar = "azsPixelLights", default = "0", label = L["Sharp Spell Light"],
				tip = L["Spells, projectiles and lamps light the ground and enemies in clean round pools instead of soft patches that jump, and more projectiles glow at once."] },
		},
	},
	{
		-- Archive packs: each box asks for its Data\packs\<name>.MPQ (hd, spellfx, foreverlight; hdcreatures and its table), which the engine
		-- mounts as it starts (`packs.rs`), so the pick takes hold after a restart. `state` names the
		-- session-only CVar the engine answers in (0 not asked for, 1 mounted, 2 not installed). A
		-- browser page loads its files from the page's host: no packs there (`native`).
		native = true,
		frame = "AZSVideoModelsPanel",
		title = L["Models"],
		sub = L["Takes hold after a restart."],
		heads = { L["Characters and Light"], L["Spell Effects"] },
		rows = {},
		boxes = {
			{ col = 1, cvar = "azsHdModels", default = "0", label = L["HD Models (after a restart)"],
				tip = L["Swaps the character models and skins for the high-resolution set. With this box on, the launcher downloads the HD pack (about 800 MB) at the next start, and it takes hold after that restart. Test version: dances and some head pieces may not fit the new models yet."],
				state = "azsHdModelsState",
				notes = {
					["1"] = L["Status: active."],
					["2"] = L["Status: not active, the HD pack is not installed. Start the game with the launcher to download it."],
				} },
			{ col = 1, cvar = "azsHdCreatures", default = "0", label = L["HD Creatures (after a restart)"],
				tip = L["Swaps the enemies' models for high-resolution remakes: wolves, worgen, ogres, ghouls, demons, elementals and over a hundred more, along with every creature that shares their model. With this box on, the launcher downloads the HD creatures pack (about 270 MB) at the next start, and it takes hold after that restart. Test version: a few creatures look slightly different in colour."],
				state = "azsHdCreaturesState",
				notes = {
					["1"] = L["Status: active."],
					["2"] = L["Status: not active, the HD creatures pack is not installed. Start the game with the launcher to download it."],
				} },
			{ col = 2, cvar = "azsSpellFx", default = "1", label = L["Revamped Spell Effects (after a restart)"],
				tip = L["Swaps many spell effects for newer ones from later expansions, the classes' spells too: Fireball, Bladestorm, Mind Flay, the hunter's shots and more. With this box on, the launcher downloads the spell effects pack (about 9 MB) at the next start, and it takes hold after that restart. Test version: some effects may not look right yet."],
				state = "azsSpellFxState",
				notes = {
					["1"] = L["Status: active."],
					["2"] = L["Status: not active, the spell effects pack is not installed. Start the game with the launcher to download it."],
				} },
			{ col = 1, cvar = "azsForeverLight", default = "0", label = L["Forever Light (after a restart)"],
				tip = L["Brightens dusk, dawn and night the way WoW Forever does: the colours of the sky, fog, sunlight and ambient light in the old world's zones. The day stays as it is. With this box on, the launcher downloads the Forever light pack (a few hundred kilobytes) at the next start, and it takes hold after that restart. Test version: some zones may look different than you are used to."],
				state = "azsForeverLightState",
				notes = {
					["1"] = L["Status: active."],
					["2"] = L["Status: not active, the Forever light pack is not installed. Start the game with the launcher to download it."],
				} },
		},
	},
};

-- What the window opened with, for Cancel, and every tab's controls, for a refresh.
local openedCVars = {};
local graphicsWidgets = {};

-- A control with `needs` (a CVar that must be on) or `needsOff` (one that must be off) is dimmed
-- while that does not hold: it still moves, but changes nothing yet. Every move of a slider, every
-- tick of a box and every refresh looks again.
local dimmers = {};
local function NeedsMet(row)
	if row.needs then
		return (tonumber(GetCVar(row.needs)) or 0) ~= 0;
	end
	return (tonumber(GetCVar(row.needsOff)) or 0) == 0;
end
local function RefreshNeeds()
	for i = 1, table.getn(dimmers) do
		dimmers[i]();
	end
end
local function DimWhenIdle(widget, row)
	if not (row.needs or row.needsOff) then
		return;
	end
	local refreshed = widget.Refresh;
	widget.Refresh = function()
		refreshed();
		RefreshNeeds();
	end;
	table.insert(dimmers, function()
		widget:SetAlpha(NeedsMet(row) and 1 or 0.45);
	end);
	RefreshNeeds();
end

-- A live change lights up Apply, as a stock control's change does (VideoOptionsPanels.lua): the
-- window greys it out as it opens, and Apply keeps what is set, so Cancel no longer puts it back.
local function LightApply()
	if VideoOptionsFrameApply then
		VideoOptionsFrameApply:Enable();
	end
end

-- The game's font, or on the hero menu the glue's own of the same look.
local function Font(game, glue)
	return _G[game] and game or glue;
end

-- The Video window's own slider look, the patch's minimal bar: two end caps, a stretched middle
-- and a diamond thumb in place of the template's backdrop and knob. Texture coordinates as the
-- stock Effects sliders set them.
local SLIDER_BAR = "Interface\\ForeverLogin\\Buttons\\minimalsliderbar-hd";
local function BarPiece(s, width, l, r, t, b)
	local tex = s:CreateTexture(nil, "ARTWORK");
	tex:SetTexture(SLIDER_BAR);
	tex:SetTexCoord(l, r, t, b);
	tex:SetWidth(width);
	tex:SetHeight(17);
	return tex;
end
local function SkinSlider(s)
	s:SetHeight(17);
	-- The game's own slider skin (ForeverLogin's, our art: the slit, the knob), as the window's other sliders wear it, not the picture
	-- file the old look named (a steel octagon and a round ball on the Gamma slider, a thin line and a diamond on these).
	if ForeverLogin and ForeverLogin.Slider then
		ForeverLogin.Slider(s);
		_G[s:GetName() .. "Text"]:SetFontObject(Font("GameFontNormalSmall", "GlueFontNormalSmall"));
		return;
	end
	s:SetBackdrop(nil);
	local thumb = s:GetThumbTexture();
	thumb:SetTexture(SLIDER_BAR);
	thumb:SetTexCoord(0.0312, 0.6562, 0.1562, 0.3047);
	thumb:SetWidth(16);
	thumb:SetHeight(15);
	local left = BarPiece(s, 11, 0.4375, 0.7812, 0.3203, 0.4531);
	left:SetPoint("LEFT", s, "LEFT", 0, 0);
	local right = BarPiece(s, 11, 0.0312, 0.375, 0.4844, 0.6172);
	right:SetPoint("RIGHT", s, "RIGHT", 0, 0);
	local middle = BarPiece(s, 1, 0, 0.0312, 0.0078, 0.1406);
	middle:SetPoint("TOPLEFT", left, "TOPRIGHT", 0, 0);
	middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", 0, 0);
	_G[s:GetName() .. "Text"]:SetFontObject(Font("GameFontNormalSmall", "GlueFontNormalSmall"));
end
-- The Interface window's HUD Scale slider (Settings.lua) wears the same look.
AZS_SkinSlider = SkinSlider;

local function CVarSlider(parent, row, anchor, first, inset)
	local s = CreateFrame("Slider", "AZSOption_" .. row.cvar, parent, "OptionsSliderTemplate");
	local gap = anchor == _G.AZSOption_renderScale and -42 or -28;
	s:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", (first and 4 or 0) + (inset or 0), gap);
	s:SetWidth(165);
	SkinSlider(s);
	local midpoint = row.midpoint;
	local half;
	if midpoint then
		-- Give each side of native resolution half the track while preserving 5% scale steps.
		half = math.ceil(math.max(midpoint - row.low, row.high - midpoint) / row.step);
		s:SetMinMaxValues(0, 2 * half);
		s:SetValueStep(1);
	else
		s:SetMinMaxValues(row.low, row.high);
		s:SetValueStep(row.step);
	end
	s.tooltipText = row.tip;
	_G[s:GetName() .. "Low"]:SetText(row.fmt(row.low));
	_G[s:GetName() .. "High"]:SetText(row.fmt(row.high));
	local text = _G[s:GetName() .. "Text"];
	s:SetScript("OnValueChanged", function(self, value)
		if midpoint then
			if value <= half then
				value = row.low + (midpoint - row.low) * value / half;
			else
				value = midpoint + (row.high - midpoint) * (value - half) / half;
			end
			value = row.low + row.step * math.floor((value - row.low) / row.step + 0.5);
		end
		text:SetText(row.label .. ": " .. row.fmt(value));
		if row.values then value = row.values[value] end
		-- Below 0 is one setting, the server's clock: always "-1", the registered default.
		local v = value < 0 and "-1" or string.format("%.2f", value);
		if tonumber(GetCVar(row.cvar)) ~= tonumber(v) then
			SetCVar(row.cvar, v);
			-- Only a real move: a refresh sets the value the CVar already holds.
			if row.onChange then row.onChange(); end
			RefreshNeeds();
			LightApply();
		end
	end);
	s.Refresh = function()
		local value = tonumber(GetCVar(row.cvar)) or tonumber(row.default);
		if row.values then
			local position = 2; -- Legacy Mild and invalid values use Medium.
			for index, stored in pairs(row.values) do
				if stored == value then position = index; break end
			end
			value = position;
		end
		if midpoint then
			if value <= midpoint then
				value = half * (value - row.low) / (midpoint - row.low);
			else
				value = half + half * (value - midpoint) / (row.high - midpoint);
			end
		end
		s:SetValue(value);
	end;
	if row.cvar == "renderScale" then
		local pixels = s:CreateFontString(nil, "ARTWORK", Font("GameFontNormalSmall", "GlueFontNormalSmall"));
		pixels:SetPoint("TOP", s, "BOTTOM", 0, -9);
		local shown;
		local function UpdateResolution()
			local resolution = AZS_WorldRenderResolution or "";
			if resolution ~= shown then
				pixels:SetText(resolution);
				shown = resolution;
			end
		end
		s:HookScript("OnShow", UpdateResolution);
		s:HookScript("OnUpdate", UpdateResolution);
		UpdateResolution();
	end
	DimWhenIdle(s, row);
	table.insert(graphicsWidgets, s);
	return s;
end

-- A pack box's status line, which the next box in its column hangs under at the box's own left edge
-- (anchored to the box, it ran into a wrapped label's status line).
local statusLines = {};

-- A live box: ticking writes its CVar at once, like the sliders.
local function LiveCheckbox(parent, box, anchor, inset)
	local b = CreateFrame("CheckButton", "AZSOption_" .. box.cvar, parent, "OptionsCheckButtonTemplate");
	-- The game's own box and tick (ForeverLogin's minimal ones, our art): the window's other boxes wear them; this one is made
	-- after that skin ran, and showed the client's square box with a yellow tick.
	if ForeverLogin and ForeverLogin.Checkbox then
		ForeverLogin.Checkbox(b);
	end
	local x = (anchor:IsObjectType("CheckButton") or statusLines[anchor]) and 0 or (inset or 0) - 4;
	b:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", x, -14);
	-- The label wraps inside its column (165 px, the sliders' width), hanging from the box's top
	-- line, where a long one ("Revamped Spell Effects (after a restart)", or a translation) ran
	-- past the window's right edge.
	local label = _G[b:GetName() .. "Text"];
	label:SetWidth(165);
	label:SetJustifyH("LEFT");
	label:ClearAllPoints();
	label:SetPoint("TOPLEFT", b, "TOPRIGHT", -2, -6);
	label:SetText(box.label);
	b.tooltipText = box.tip;
	b.setFunc = function(value)
		SetCVar(box.cvar, value == "1" and "1" or "0");
	end;
	-- OptionsCheckButtonTemplate's own OnClick only plays the toggle sound, so the click writes
	-- here. Its own copy, not Settings.lua's helper: the hero menu's glue VM loads only this file.
	b:HookScript("OnClick", function(self)
		self.setFunc(self:GetChecked() and "1" or "0");
		RefreshNeeds();
		LightApply();
	end);
	b.Refresh = function()
		b:SetChecked(GetCVar(box.cvar) == "1");
	end;
	-- A box with a `state` CVar says under it what the engine made of it at this start
	-- (session-only), and that a tick it has not seen yet waits for the next start.
	if box.state then
		local line = parent:CreateFontString(nil, "ARTWORK", Font("GameFontNormalSmall", "GlueFontNormalSmall"));
		-- Under the label however many lines it wrapped to, back at the box's left edge.
		line:SetPoint("TOPLEFT", label, "BOTTOMLEFT", -20, -3);
		line:SetWidth(180);
		line:SetJustifyH("LEFT");
		statusLines[line] = true;
		b.statusLine = line;
		local check = b.Refresh;
		b.Refresh = function()
			check();
			local on, state = GetCVar(box.cvar) == "1", GetCVar(box.state);
			if on and state == "0" then
				line:SetText(L["Status: restart the game with the launcher to switch it on."]);
			elseif not on and state == "1" then
				line:SetText(L["Status: active until the game restarts."]);
			else
				line:SetText(on and box.notes[state] or "");
			end
		end;
		b:HookScript("OnClick", b.Refresh);
	end
	DimWhenIdle(b, box);
	table.insert(graphicsWidgets, b);
	return b;
end

-- The game's dropdown, or on the hero menu the glue's own of the same shape.
local function DropDownKit()
	if UIDropDownMenu_Initialize then
		return "UIDropDownMenuTemplate", {
			Initialize = UIDropDownMenu_Initialize, CreateInfo = UIDropDownMenu_CreateInfo,
			AddButton = UIDropDownMenu_AddButton, SetSelectedValue = UIDropDownMenu_SetSelectedValue,
			SetText = UIDropDownMenu_SetText, SetWidth = UIDropDownMenu_SetWidth,
		};
	elseif GlueDropDownMenu_Initialize then
		-- The glue's older calls take the frame last (GlueDropDownMenu.lua:619, 636).
		return "GlueDropDownMenuTemplate", {
			Initialize = GlueDropDownMenu_Initialize, CreateInfo = GlueDropDownMenu_CreateInfo,
			AddButton = GlueDropDownMenu_AddButton, SetSelectedValue = GlueDropDownMenu_SetSelectedValue,
			SetText = function(frame, text) GlueDropDownMenu_SetText(text, frame); end,
			SetWidth = function(frame, width) GlueDropDownMenu_SetWidth(width, frame); end,
		};
	end
end
-- The game's drop-down skin (ForeverLogin's, style 2: the case, our art) for a drop-down made here, after the skin ran: the window's own
-- (Resolution, Multisampling, Refresh) wear it, these showed the client's default frame.
local function SkinDropDown(d)
	if ForeverLogin and ForeverLogin.DropDown and UIDropDownMenu_Initialize then
		pcall(ForeverLogin.DropDown, d, 2);
	end
end
local function LiveModeDropdown(parent, group, anchor, inset)
	local template, DD = DropDownKit();
	if not template then return anchor, inset end
	local dropdownInset = 16;
	local d = CreateFrame("Frame", "AZSOption_" .. group.id, parent, template);
	SkinDropDown(d);
	local label = d:CreateFontString(nil, "ARTWORK", Font("GameFontNormalSmall", "GlueFontNormalSmall"));
	label:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", inset or 0, -12);
	label:SetText(group.label);
	d:SetPoint("TOPLEFT", label, "BOTTOMLEFT", -dropdownInset, -3);
	DD.SetWidth(d, 155);

	local function IsSelected(option)
		return tonumber(GetCVar(option.cvar)) == tonumber(option.value or "1");
	end
	local function Available(option)
		return (not option.windows or AZS_NATIVE_WINDOWS)
			and (not option.driver or option.driver == GetCVar("azsLatencyDriver"))
			and (not option.savedOnly or IsSelected(option));
	end
	local function Current()
		-- Match the renderer's priority for profiles saved by the old independent checkboxes.
		for i = 2, #group.options do
			local option = group.options[i];
			if Available(option) and IsSelected(option) then
				return i;
			end
		end
		return 1;
	end
	d.Refresh = function()
		local i = Current();
		DD.SetSelectedValue(d, i);
		DD.SetText(d, group.options[i].text);
	end;
	DD.Initialize(d, function()
		local current = Current();
		local backend = GetCVar("gxApi");
		for i, option in ipairs(group.options) do
			if Available(option) then
				local info = DD.CreateInfo();
				info.text = option.text;
				info.value = i;
				info.checked = i == current;
				local disabled = option.backend ~= nil and option.backend ~= backend;
				info.disabled = disabled;
				if option.tip then
					info.tooltipOnButton = true;
					info.tooltipWhileDisabled = disabled;
					info.tooltipTitle = option.text;
					info.tooltipText = option.tip;
				end
				info.func = function()
					if disabled then return end
					for _, other in ipairs(group.options) do
						if other.cvar and other.cvar ~= option.cvar and GetCVar(other.cvar) ~= "0" then
							SetCVar(other.cvar, "0");
						end
					end
					if option.cvar then
						SetCVar(option.cvar, option.value or "1");
					end
					if group.onSelect then group.onSelect(); end
					d.Refresh();
					LightApply();
				end;
				DD.AddButton(info);
			end
		end
	end);
	table.insert(graphicsWidgets, d);
	d.Refresh();
	return d, dropdownInset;
end

local function EachModeCVar(tab, f)
	for _, group in ipairs(tab.dropdowns or {}) do
		for _, option in ipairs(group.options) do
			if option.cvar then f(option) end
		end
	end
end

local function EachGraphicsCVar(f)
	for t = 1, table.getn(GRAPHICS_TABS) do
		local tab = GRAPHICS_TABS[t];
		for i = 1, table.getn(tab.rows) do
			f(tab.rows[i]);
		end
		for i = 1, table.getn(tab.boxes) do
			f(tab.boxes[i]);
		end
		EachModeCVar(tab, f);
	end
end

local function LoadGraphics()
	EachGraphicsCVar(function(row)
		openedCVars[row.cvar] = GetCVar(row.cvar);
	end);
	-- A shader pack also drives effects that have no slider of their own (god rays, lit fog).
	for _, driven in ipairs(SHADER_DRIVEN) do
		openedCVars[driven[1]] = GetCVar(driven[1]);
	end
	openedCVars.uiScale = GetCVar("uiScale");
	openedCVars.useUiScale = GetCVar("useUiScale");
	openedCVars.azsFrameGen = GetCVar("azsFrameGen");
	openedCVars.azsShowFps = GetCVar("azsShowFps");
	openedCVars.azsUiZoom = GetCVar("azsUiZoom");
	-- What a graphics preset sets (the browser's), Cancel puts back too.
	if AZS_GraphicsPreset then
		for name in pairs(AZS_GraphicsPreset("normal")) do
			openedCVars[name] = GetCVar(name);
		end
	end
end

-- Cancel: the live controls' CVars back to what the window opened with.
local function RestoreGraphics()
	for cvar, value in pairs(openedCVars) do
		if value and GetCVar(cvar) ~= value then
			SetCVar(cvar, value);
		end
	end
end

local function RefreshGraphics()
	for i = 1, table.getn(graphicsWidgets) do
		graphicsWidgets[i].Refresh();
	end
end

-- Writes the chosen shader pack at the chosen Intensity into every driven CVar (Off: their
-- defaults), then shows it on every slider. The refresh writes nothing back (a slider only calls
-- out on a real move), and the guard keeps a nested call out all the same.
local applyingPack = false;
ApplyShaderPack = function()
	if applyingPack then return end
	applyingPack = true;
	local pack = SHADER_PACKS[tonumber(GetCVar("azsShaderPack")) or 0] or {};
	local k = math.max(0, math.min(1, tonumber(GetCVar("azsShaderIntensity")) or 1));
	for _, driven in ipairs(SHADER_DRIVEN) do
		local cvar, default, kind = driven[1], driven[2], driven[3];
		local v = default + ((pack[cvar] or default) - default) * k;
		local value;
		if kind == "switch" then
			value = v >= 0.5 and "1" or "0";
		elseif kind == "level" then
			value = tostring(math.floor(v + 0.5));
		else
			value = string.format("%.2f", v);
		end
		if tonumber(GetCVar(cvar)) ~= tonumber(value) then
			SetCVar(cvar, value);
		end
	end
	RefreshGraphics();
	applyingPack = false;
end

local function BuildGraphicsTab(tab)
	local p = CreateFrame("Frame", tab.frame, VideoOptionsFramePanelContainer);
	p.name = tab.title;
	p:Hide();
	local title = p:CreateFontString(nil, "ARTWORK", Font("GameFontNormalLarge", "GlueFontNormalLarge"));
	title:SetPoint("TOPLEFT", 16, -16);
	title:SetText(tab.title);
	local sub = p:CreateFontString(nil, "ARTWORK", Font("GameFontHighlightSmall", "GlueFontHighlightSmall"));
	sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8);
	sub:SetText(tab.sub or L["Changes show at once; Cancel puts them back."]);
	local heads = {};
	for col = 1, 2 do
		local h = p:CreateFontString(nil, "ARTWORK", Font("GameFontNormal", "GlueFontNormal"));
		h:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", (col - 1) * 200, -16);
		h:SetText(tab.heads[col] or "");
		heads[col] = h;
	end
	local below = { heads[1], heads[2] };
	local insets = {};
	-- A `top` dropdown heads its column, above the sliders (the shader pack over its Intensity).
	local topInsets = {};
	for _, group in ipairs(tab.dropdowns or {}) do
		if group.top and (not group.desktop or not AZS_WEB) then
			below[group.col], topInsets[group.col] = LiveModeDropdown(p, group, below[group.col]);
		end
	end
	-- A `top` box heads its column, above the sliders it switches (Forever Fog over the fog layer's).
	for i = 1, table.getn(tab.boxes) do
		local box = tab.boxes[i];
		if box.top and (not box.desktop or not AZS_WEB) and (not box.windows or AZS_NATIVE_WINDOWS)
			and (not box.heroMenu or GlueParent) then
			below[box.col] = LiveCheckbox(p, box, below[box.col]);
			topInsets[box.col] = 8;
		end
	end
	for i = 1, table.getn(tab.rows) do
		local row = tab.rows[i];
		-- `desktop`: a row the browser page does not offer, like a box of the same name (the fog group).
		if not (row.desktop and AZS_WEB) then
			local inset = topInsets[row.col];
			topInsets[row.col] = nil;
			below[row.col] = CVarSlider(p, row, below[row.col], below[row.col] == heads[row.col], inset);
		end
	end
	for _, group in ipairs(tab.dropdowns or {}) do
		if not group.top and (not group.desktop or not AZS_WEB) then
			local col = group.col;
			below[col], insets[col] = LiveModeDropdown(p, group, below[col], insets[col]);
		end
	end
	for i = 1, table.getn(tab.boxes) do
		local box = tab.boxes[i];
		if not box.top and (not box.desktop or not AZS_WEB) and (not box.windows or AZS_NATIVE_WINDOWS) then
			local b = LiveCheckbox(p, box, below[box.col], insets[box.col]);
			below[box.col] = b.statusLine or b;
		end
	end
	-- A column with nothing left on this platform loses its head (the browser's Advanced Lighting has no fog column).
	for col = 1, 2 do
		if below[col] == heads[col] then
			heads[col]:SetText("");
		end
	end
	-- Every control applies as it moves, so Okay has nothing left to write.
	p.okay = LoadGraphics;
	p.cancel = RestoreGraphics;
	p.default = function()
		for i = 1, table.getn(tab.rows) do
			SetCVar(tab.rows[i].cvar, tab.rows[i].default);
		end
		for i = 1, table.getn(tab.boxes) do
			SetCVar(tab.boxes[i].cvar, tab.boxes[i].default);
		end
		EachModeCVar(tab, function(option) SetCVar(option.cvar, "0") end);
		-- A dropdown that drives more (the shader pack, back to Off) applies its first option.
		for _, group in ipairs(tab.dropdowns or {}) do
			if group.onSelect then group.onSelect(); end
		end
		RefreshGraphics();
	end;
	p.refresh = RefreshGraphics;
	OptionsFrame_AddCategory(VideoOptionsFrame, p);
	if tab.frame == "AZSVideoPerformancePanel" then
		local list = VideoOptionsFrame.categoryList;
		for i, panel in ipairs(list) do
			if panel == VideoOptionsResolutionPanel and list[#list] == p then
				table.remove(list);
				table.insert(list, i + 1, p);
				VideoOptionsFrame.categoryFrame:update();
				break;
			end
		end
	end
end

-- The interface scale on the Resolution page, in the slot under Multisampling where the game's
-- own Use UI Scale box and slider sit (taken off here: one control for both rows). All the way
-- left is Auto, useUiScale off, the window's size picking the scale. It applies when the mouse
-- lets go, since a UI rescaling under the cursor would drag the thumb with it.
local UI_SCALE_AUTO, UI_SCALE_LOW, UI_SCALE_HIGH = 0.6, 0.65, 1.25;
local function IsAutoScale(v)
	return v < UI_SCALE_LOW - 0.025;
end
local function CurrentUIScale()
	if GetCVar("useUiScale") ~= "1" then
		return UI_SCALE_AUTO;
	end
	return tonumber(GetCVar("uiScale")) or 1;
end
local function ApplyUIScale(v)
	if IsAutoScale(v) then
		if GetCVar("useUiScale") ~= "0" then
			SetCVar("useUiScale", "0");
			LightApply();
		end
		return;
	end
	local s = string.format("%.2f", v);
	if tonumber(GetCVar("uiScale")) ~= tonumber(s) then
		SetCVar("uiScale", s);
		LightApply();
	end
	if GetCVar("useUiScale") ~= "1" then
		SetCVar("useUiScale", "1");
		LightApply();
	end
end

-- Off the page and out of its controls, so Okay and Defaults leave the setting to its new control.
local function TakeOffResolutionControl(name)
	local frame = _G[name];
	if not frame then
		return;
	end
	local controls = VideoOptionsResolutionPanel.controls;
	if controls then
		for i = table.getn(controls), 1, -1 do
			if controls[i] == frame then
				table.remove(controls, i);
			end
		end
	end
	frame:Hide();
	frame.Show = function() end;
end

local function BuildUIScale()
	local panel = VideoOptionsResolutionPanel;
	TakeOffResolutionControl("VideoOptionsResolutionPanelUseUIScale");
	TakeOffResolutionControl("VideoOptionsResolutionPanelUIScaleSlider");
	-- The hero menu's screens keep their own size; the slider sets the game's.
	local glue = GlueParent ~= nil;
	local s = CreateFrame("Slider", "AZSOption_uiScale", panel, "OptionsSliderTemplate");
	s:SetPoint("TOPLEFT", VideoOptionsResolutionPanelMultiSampleDropDown, "BOTTOMLEFT", 20, -20);
	s:SetWidth(200);
	SkinSlider(s);
	s:SetMinMaxValues(UI_SCALE_AUTO, UI_SCALE_HIGH);
	s:SetValueStep(0.05);
	s.tooltipText = L["The size of the game's interface: frames, bars and text. Auto follows the window's size."]
		.. (glue and L[" The hero menu keeps its own size."] or "");
	_G[s:GetName() .. "Low"]:SetText(L["Auto"]);
	_G[s:GetName() .. "High"]:SetText(Percent(UI_SCALE_HIGH));
	local text = _G[s:GetName() .. "Text"];
	local label = glue and L["Interface Scale (in game): "] or L["Interface Scale: "];
	s:SetScript("OnValueChanged", function(self, value)
		text:SetText(label .. (IsAutoScale(value) and L["Auto"] or Percent(value)));
		if not self.held then
			ApplyUIScale(value);
		end
	end);
	s:SetScript("OnMouseDown", function(self)
		self.held = true;
	end);
	s:SetScript("OnMouseUp", function(self)
		self.held = nil;
		ApplyUIScale(self:GetValue());
	end);
	s.Refresh = function()
		s.held = true;
		s:SetValue(CurrentUIScale());
		s.held = nil;
	end;
	table.insert(graphicsWidgets, s);
	-- Defaults puts the scale back to Auto with the page's own rows.
	local default = panel.default;
	panel.default = function(...)
		if default then
			default(...);
		end
		SetCVar("useUiScale", "0");
		s.Refresh();
	end;
end

-- The render backend on the General page (the stock Resolution page, renamed), in the right
-- column under Maximized, where Disable Resize stood (taken off: benilla reads it nowhere): Automatic (Vulkan where
-- it runs, the other one after the GPU device was lost), Vulkan or DirectX 12. The engine reads
-- azsGxApi as it starts, so a pick takes effect on the next start. The pick is staged: nothing is
-- written until Apply or Okay, and the dialog that follows (AskGxRestart) restarts the game or
-- takes the change back. The line under the list names the backend this session runs on
-- (gxApi). A browser page has no choice.
local GX_APIS = {
	{ value = "auto", text = L["Automatic"] },
	{ value = "vulkan", text = "Vulkan" },
	{ value = "dx12", text = "DirectX 12" },
};
local function GxApiText(value)
	for i = 1, table.getn(GX_APIS) do
		if GX_APIS[i].value == value then
			return GX_APIS[i].text;
		end
	end
	return value;
end
local function CurrentGxApi()
	local v = GetCVar("azsGxApi");
	if v ~= "vulkan" and v ~= "dx12" then
		v = "auto";
	end
	return v;
end
-- The pick not yet applied (nil: none). Dropped each time the window opens (BuildGraphics).
local stagedGxApi;
-- Apply or Okay saves the staged pick, but the game must restart to run on it, and a run is never
-- quit from the world (GameMenu.lua): the dialog says so, Okay keeps the pick for the next start
-- and Revert Change takes it back.
local function AskGxRestart(value, revert)
	StaticPopupDialogs["AZS_GX_API"] = {
		text = L["The graphics API changes to %s when the game restarts."],
		button1 = OKAY,
		button2 = L["Revert Change"],
		OnCancel = function(_, reason)
			if reason ~= "override" then
				revert();
			end
		end,
		timeout = 0,
		whileDead = 1,
	};
	if StaticPopup_Hide then
		StaticPopup_Hide("AZS_GX_API");
	end
	StaticPopup_Show("AZS_GX_API", GxApiText(value));
end
local function BuildGxApi()
	local panel, below = VideoOptionsResolutionPanel, VideoOptionsResolutionPanelMaximized;
	local template, DD = DropDownKit();
	if not template or not panel or not below then
		return;
	end
	local d = CreateFrame("Frame", "AZSOption_azsGxApi", panel, template);
	SkinDropDown(d);
	d:SetPoint("TOPLEFT", below, "BOTTOMLEFT", -12, -16);
	local label = d:CreateFontString(nil, "BACKGROUND", Font("GameFontNormalSmall", "GlueFontNormalSmall"));
	label:SetPoint("BOTTOMLEFT", d, "TOPLEFT", 16, 3);
	label:SetText(L["Graphics API (after a restart)"]);
	local now = d:CreateFontString(nil, "BACKGROUND", Font("GameFontHighlightSmall", "GlueFontHighlightSmall"));
	now:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 16, 0);
	now:SetWidth(300);
	now:SetJustifyH("LEFT");
	d.note = now;
	local function Show(value)
		DD.SetSelectedValue(d, value);
		DD.SetText(d, GxApiText(value));
		local live = GetCVar("gxApi");
		local text = "";
		if live == "vulkan" or live == "dx12" then
			text = string.format(L["Running on: %s"], GxApiText(live));
			-- The start passed the pick over: its last start on that API never drew a frame.
			local skipped = GetCVar("azsGxApiSkipped");
			if skipped == CurrentGxApi() and skipped ~= live then
				text = text .. "\n" .. string.format(L["%s did not start last time."], GxApiText(skipped));
			end
		end
		now:SetText(text);
	end
	-- Apply and Okay write the staged pick and ask for the restart. Cancel, or closing the window,
	-- leaves the CVar as it was.
	local function CommitGxApi()
		local value = stagedGxApi;
		if not value then
			return;
		end
		stagedGxApi = nil;
		local previous = CurrentGxApi();
		SetCVar("azsGxApi", value);
		d.Refresh();
		AskGxRestart(value, function()
			SetCVar("azsGxApi", previous);
			d.Refresh();
		end);
	end
	for _, name in ipairs({ "VideoOptionsFrameApply", "VideoOptionsFrameOkay" }) do
		local button = _G[name];
		if button then
			button:HookScript("OnClick", CommitGxApi);
		end
	end
	DD.Initialize(d, function()
		local current = stagedGxApi or CurrentGxApi();
		for i = 1, table.getn(GX_APIS) do
			local value = GX_APIS[i].value;
			local info = DD.CreateInfo();
			info.text = GX_APIS[i].text;
			info.value = value;
			info.checked = value == current;
			info.func = function()
				stagedGxApi = value ~= CurrentGxApi() and value or nil;
				Show(value);
				-- Apply stays greyed out until a stock control changes: this pick is a change too.
				if stagedGxApi and VideoOptionsFrameApply then
					VideoOptionsFrameApply:Enable();
				end
			end;
			DD.AddButton(info);
		end
	end);
	DD.SetWidth(d, 150);
	d.Refresh = function()
		Show(stagedGxApi or CurrentGxApi());
	end;
	table.insert(graphicsWidgets, d);
end

-- Frame generation (AMD FSR 3): one generated frame between every two real ones, on Vulkan. The
-- box is live on Vulkan. It takes over the old Reduce Input Lag slot when that setting is in
-- Performance. Keep the full-width Brightness block below Show FPS in the right column.
local function BuildFrameGen()
	local panel, lag = VideoOptionsResolutionPanel, VideoOptionsResolutionPanelFixInputLag;
	if not panel or not lag then
		return;
	end
	local b = LiveCheckbox(panel, {
		cvar = "azsFrameGen",
		label = L["Frame Generation (FSR 3)"],
		tip = L["Shows a generated frame between every two real ones, so the game looks about twice as smooth. Vulkan only. Test version: moving units may smear."],
	}, lag);
	b:ClearAllPoints();
	if AZSOption_latency then
		b:SetPoint("TOPLEFT", lag, "TOPLEFT", 0, 0);
		TakeOffResolutionControl("VideoOptionsResolutionPanelFixInputLag");
	else
		b:SetPoint("TOPLEFT", lag, "BOTTOMLEFT", 0, -4);
	end
	local brightness = VideoOptionsResolutionPanelBrightness;
	if brightness then
		brightness:ClearAllPoints();
		brightness:SetPoint("TOPLEFT", lag, "BOTTOMLEFT", 0, -40 - b:GetHeight());
	end
	-- The tooltip says what the engine made of the box (`azsFrameGenState`, session-only).
	local tip, refresh = b.tooltipText, b.Refresh;
	local notes = {
		on = L["Status: active."],
		needs_vulkan = L["Status: not active, it needs Vulkan."],
		failed = L["Status: could not start on this system (see the log)."],
	};
	local function StateTip()
		local note = notes[GetCVar("azsFrameGenState") or ""];
		b.tooltipText = note and (tip .. "\n\n" .. note) or tip;
	end
	b.Refresh = function()
		refresh();
		if GetCVar("gxApi") == "vulkan" then
			b:Enable();
		else
			b:Disable();
		end
		StateTip();
	end;
	b:HookScript("OnEnter", function(self)
		StateTip();
		if GameTooltip:IsOwned(self) then
			GameTooltip:SetText(self.tooltipText, nil, nil, nil, nil, 1);
		end
	end);
	b.Refresh();
end

-- ─── Phones and the browser ──────────────────────────────────────────────────────────────────────

-- A touch screen: a phone or a tablet (AZS_TouchInfo, the browser and Android builds).
local function TouchScreen()
	return AZS_TouchInfo and (AZS_TouchInfo()) and true or false;
end

-- On a touch screen a settings window fills the screen's height (or width), as big as its text
-- can get, and a slider's thin bar takes a thumb's height of touch, once per slider.
local function TouchFriendly(window)
	if not (window and TouchScreen()) then
		return;
	end
	local parent = window:GetParent();
	local top, bottom = parent and parent:GetTop(), parent and parent:GetBottom();
	local left, right = parent and parent:GetLeft(), parent and parent:GetRight();
	local h, w = window:GetHeight(), window:GetWidth();
	if top and bottom and left and right and h and w and h > 0 and w > 0 then
		local fit = math.min(0.96 * (top - bottom) / h, 0.98 * (right - left) / w);
		window:SetScale(math.abs(fit - 1) > 0.02 and fit or 1);
	end
	local function Walk(f)
		if f:IsObjectType("Slider") and not f.azsTouch then
			f.azsTouch = true;
			f:SetHitRectInsets(-6, -6, -12, -12);
		end
		for _, child in ipairs({ f:GetChildren() }) do
			Walk(child);
		end
	end
	Walk(window);
end

-- The interface zoom (azsUiZoom): the hero menu and the game laid out on a root 768 / zoom units
-- tall, so text and buttons are that much bigger on the screen. It applies when the finger or the
-- mouse lets go: a zoom under the thumb would move the slider away from it.
local UI_ZOOM_LOW, UI_ZOOM_HIGH = 1, 2;
local function BuildUiZoom(anchor)
	local s = CreateFrame("Slider", "AZSOption_azsUiZoom", VideoOptionsResolutionPanel, "OptionsSliderTemplate");
	s:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -40);
	s:SetWidth(200);
	SkinSlider(s);
	s:SetMinMaxValues(UI_ZOOM_LOW, UI_ZOOM_HIGH);
	s:SetValueStep(0.1);
	s.tooltipText = L["Makes the whole interface bigger, the hero menu too, for phones and small screens. It changes when you let go of the slider."];
	_G[s:GetName() .. "Low"]:SetText(Percent(UI_ZOOM_LOW));
	_G[s:GetName() .. "High"]:SetText(Percent(UI_ZOOM_HIGH));
	local text = _G[s:GetName() .. "Text"];
	local function Apply(value)
		local v = string.format("%.1f", value);
		if tonumber(GetCVar("azsUiZoom")) ~= tonumber(v) then
			SetCVar("azsUiZoom", v);
			LightApply();
			-- The window fits the screen again once the new zoom has laid it out, a frame later.
			s.refit = 2;
		end
	end
	s:SetScript("OnUpdate", function(self)
		if self.refit then
			self.refit = self.refit - 1;
			if self.refit <= 0 then
				self.refit = nil;
				TouchFriendly(VideoOptionsFrame);
			end
		end
	end);
	s:SetScript("OnValueChanged", function(self, value)
		text:SetText(L["Interface Zoom: "] .. Percent(value));
		if not self.held then
			Apply(value);
		end
	end);
	s:SetScript("OnMouseDown", function(self)
		self.held = true;
	end);
	s:SetScript("OnMouseUp", function(self)
		self.held = nil;
		Apply(self:GetValue());
	end);
	s.Refresh = function()
		s.held = true;
		s:SetValue(tonumber(GetCVar("azsUiZoom")) or UI_ZOOM_LOW);
		s.held = nil;
	end;
	table.insert(graphicsWidgets, s);
	return s;
end

-- The graphics presets, the browser's device tiers (AZS_GraphicsPreset): one pick sets every
-- setting a tier's profile touches, and the list names the preset the settings match, else Custom.
local GRAPHICS_PRESETS = {
	{ tier = "phone", text = L["Phone (fastest)"] },
	{ tier = "low", text = L["Light (weak computers)"] },
	{ tier = "normal", text = L["Full (browser default)"] },
};
local function PresetMatches(values)
	for name, value in pairs(values) do
		local now, want = tonumber(GetCVar(name)), tonumber(value);
		if now and want then
			-- A knob may round what it is given (World Resolution keeps 5 % steps).
			if math.abs(now - want) > 0.02 * math.max(1, math.abs(want)) then
				return false;
			end
		elseif GetCVar(name) ~= value then
			return false;
		end
	end
	return true;
end
-- After a pick: every page of the window shows the new values, the stock pages' sliders too.
local function RefreshVideoPages()
	RefreshGraphics();
	for _, page in ipairs(VideoOptionsFrame.categoryList or {}) do
		if page.refresh then
			pcall(page.refresh, page);
		end
	end
end
local function BuildGraphicsPreset(anchor)
	local template, DD = DropDownKit();
	if not (template and AZS_GraphicsPreset) then
		return nil;
	end
	local panel = VideoOptionsResolutionPanel;
	local label = panel:CreateFontString(nil, "ARTWORK", Font("GameFontNormalSmall", "GlueFontNormalSmall"));
	label:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -20);
	label:SetText(L["Graphics Preset"]);
	local d = CreateFrame("Frame", "AZSOption_graphicsPreset", panel, template);
	SkinDropDown(d);
	d:SetPoint("TOPLEFT", label, "BOTTOMLEFT", -16, -3);
	DD.SetWidth(d, 170);
	local tip = L["Sets the performance settings all at once: Phone is the lightest, Full the browser's own defaults. Changes you make afterwards stay."];
	local function Current()
		for i, preset in ipairs(GRAPHICS_PRESETS) do
			if PresetMatches(AZS_GraphicsPreset(preset.tier)) then
				return i;
			end
		end
	end
	d.Refresh = function()
		local i = Current();
		DD.SetSelectedValue(d, i or 0);
		DD.SetText(d, i and GRAPHICS_PRESETS[i].text or L["Custom"]);
	end;
	DD.Initialize(d, function()
		local current = Current();
		for i, preset in ipairs(GRAPHICS_PRESETS) do
			local info = DD.CreateInfo();
			info.text = preset.text;
			info.value = i;
			info.checked = i == current;
			info.tooltipOnButton = true;
			info.tooltipTitle = preset.text;
			info.tooltipText = tip;
			info.func = function()
				for name, value in pairs(AZS_GraphicsPreset(preset.tier)) do
					if GetCVar(name) ~= value then
						SetCVar(name, value);
					end
				end
				RefreshVideoPages();
				LightApply();
			end;
			DD.AddButton(info);
		end
	end);
	table.insert(graphicsWidgets, d);
	d.Refresh();
	return d;
end

-- The browser's General page. The rows a page cannot use are gone (resolution, refresh rate,
-- vsync and the rest), and the stock layout hung Multisampling, the Windowed box and the
-- Brightness box off them, so they piled up at the top. Laid out again: Multisampling, the
-- interface scale and the interface zoom on the left over Brightness; Fullscreen, Show FPS and the
-- graphics preset on the right.
local function WebGeneralLayout(fps)
	local panel = VideoOptionsResolutionPanel;
	local multi = VideoOptionsResolutionPanelMultiSampleDropDown;
	local windowed = VideoOptionsResolutionPanelWindowed;
	if not (panel and multi and windowed) then
		return;
	end
	multi:ClearAllPoints();
	multi:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -92);
	windowed:ClearAllPoints();
	windowed:SetPoint("TOPLEFT", panel, "TOPLEFT", 330, -100);
	local zoom = BuildUiZoom(_G.AZSOption_uiScale or multi);
	BuildGraphicsPreset(fps or windowed);
	local brightness = VideoOptionsResolutionPanelBrightness;
	if brightness then
		brightness:ClearAllPoints();
		brightness:SetPoint("TOPLEFT", zoom, "BOTTOMLEFT", -4, -40);
	end
end

-- The stock Resolution page holds more than the resolution: the list and its title say General.
local function GeneralPage()
	local panel = VideoOptionsResolutionPanel;
	if not panel then
		return;
	end
	panel.name = L["General"];
	local title = _G["VideoOptionsResolutionPanelTitle"];
	if title then
		title:SetText(L["General"]);
	end
	local grayscale = VideoOptionsResolutionPanelBrightnessGrayScale;
	if grayscale then
		grayscale:Hide();
		VideoOptionsResolutionPanelBrightness:SetHeight(54);
	end
	local api = AZSOption_azsGxApi;
	local anchor = api or (AZS_WEB and VideoOptionsResolutionPanelWindowed or VideoOptionsResolutionPanelMaximized);
	if anchor then
		local fps = LiveCheckbox(panel, {
			cvar = "azsShowFps",
			label = L["Show FPS"],
			tip = L["Frames per second and frame time at the top of the screen; with frame generation on, the generated frames too."],
		}, anchor);
		if api then
			-- Under the API's note, so a second line of it moves Show FPS down with it, and the
			-- full-width Brightness box under Show FPS (-206: back to the left column's edge).
			fps:ClearAllPoints();
			fps:SetPoint("TOPLEFT", api.note, "BOTTOMLEFT", -4, -8);
			local brightness = VideoOptionsResolutionPanelBrightness;
			if brightness then
				brightness:ClearAllPoints();
				brightness:SetPoint("TOPLEFT", fps, "BOTTOMLEFT", -206, -4);
			end
		end
		local default = panel.default;
		panel.default = function(...)
			if default then
				default(...);
			end
			fps.setFunc("0");
			fps.Refresh();
		end;
		if AZS_WEB then
			WebGeneralLayout(fps);
		end
	end
end

local function BuildGraphics()
	for t = 1, table.getn(GRAPHICS_TABS) do
		if not (AZS_WEB and GRAPHICS_TABS[t].native) then
			BuildGraphicsTab(GRAPHICS_TABS[t]);
		end
	end
	if VideoOptionsResolutionPanel and VideoOptionsResolutionPanelMultiSampleDropDown then
		BuildUIScale();
	end
	-- A dropdown that fails to build must not take the rest of the window with it.
	if not AZS_WEB then
		local ok, err = pcall(BuildGxApi);
		if not ok and geterrorhandler then
			geterrorhandler()(err);
		end
		ok, err = pcall(BuildFrameGen);
		if not ok and geterrorhandler then
			geterrorhandler()(err);
		end
	end
	GeneralPage();
	-- Cancel puts back what this opening of the window started from.
	VideoOptionsFrame:HookScript("OnShow", function(self)
		stagedGxApi = nil;
		LoadGraphics();
		RefreshGraphics();
		TouchFriendly(self);
	end);
	for _, name in ipairs({ "AudioOptionsFrame", "InterfaceOptionsFrame" }) do
		local window = _G[name];
		if window then
			window:HookScript("OnShow", TouchFriendly);
		end
	end
end

-- Without the stock Video window (a VM missing its file) there is nothing to hang the tabs on.
if VideoOptionsFrame and VideoOptionsFramePanelContainer and OptionsFrame_AddCategory then
	BuildGraphics();
end
