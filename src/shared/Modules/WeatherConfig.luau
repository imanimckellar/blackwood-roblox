-- ReplicatedStorage > Modules > WeatherConfig
-- The mood of the mall: a cold, rainy midnight. Inside it is nearly black except
-- for flickering fluorescents, emergency lights, fires and your flashlight.
-- AmbienceService (server) applies the lighting, sky and post-processing;
-- WeatherController (each player) draws the rain, splashes and lightning.
-- Roblox has no custom shaders, so the "shader" look comes from Lighting's
-- post-processing effects below (colour grading, bloom, sun rays, depth of field).

local WeatherConfig = {}

-- Lighting ---------------------------------------------------------------------------
WeatherConfig.LIGHTING = {
	ClockTime = 0.3,                                 -- just after midnight; the moon lights the skylight
	Brightness = 1.6,
	Ambient = Color3.fromRGB(60, 62, 72),            -- indoors: dark but readable (raise this if it's too dark)
	OutdoorAmbient = Color3.fromRGB(90, 96, 118),     -- outdoors: cold moonlight
	ColorShift_Top = Color3.fromRGB(40, 50, 70),
	ColorShift_Bottom = Color3.fromRGB(0, 0, 0),
	EnvironmentDiffuseScale = 0.2,
	EnvironmentSpecularScale = 0.6,                  -- wet, shiny surfaces
	ExposureCompensation = 0.6,
	GlobalShadows = true,
	ShadowSoftness = 0.3,
	GeographicLatitude = 52,
}

WeatherConfig.ATMOSPHERE = {
	Density = 0.32,
	Offset = 0.1,
	Color = Color3.fromRGB(60, 64, 76),
	Decay = Color3.fromRGB(20, 22, 30),
	Glare = 0,
	Haze = 2,
}

WeatherConfig.CLOUDS = {
	Cover = 0.88,
	Density = 0.8,
	Color = Color3.fromRGB(30, 32, 40),
}

-- Post-processing ("shaders") -----------------------------------------------------------
WeatherConfig.COLOR_GRADE = {   -- desaturated, cold, crushed blacks
	Brightness = 0.02,
	Contrast = 0.2,
	Saturation = -0.4,
	TintColor = Color3.fromRGB(215, 225, 235),     -- a faint cold, sickly blue
}
WeatherConfig.BLOOM = { Intensity = 0.9, Size = 28, Threshold = 1.2 }   -- makes fire, signs and neon glow
WeatherConfig.SUN_RAYS = { Intensity = 0.03, Spread = 0.5 }
WeatherConfig.DEPTH_OF_FIELD = { FarIntensity = 0.2, FocusDistance = 40, InFocusRadius = 60, NearIntensity = 0 }

-- Flashlight (every player carries one; T toggles it) ------------------------------------------
WeatherConfig.FLASHLIGHT = {
	Brightness = 4,
	Range = 80,
	Angle = 48,
	Color = Color3.fromRGB(255, 240, 215),
	Shadows = true,
}
-- A faint glow around your own character so you never lose sight of yourself.
WeatherConfig.SELF_GLOW = { Brightness = 0.35, Range = 9 }

-- Wet ground: a little reflectance on the floor tiles.
WeatherConfig.WET_REFLECTANCE = 0.06

-- Rain (drawn on each player's computer around their camera) ----------------------------------
WeatherConfig.RAIN_ENABLED = true
WeatherConfig.RAIN_RATE = 1600          -- drops per second (lowered automatically on low graphics settings)
WeatherConfig.RAIN_AREA = 100           -- studs across, centred on the camera
WeatherConfig.RAIN_HEIGHT = 55          -- studs above the camera where drops start
WeatherConfig.RAIN_SPEED = 120
WeatherConfig.RAIN_WIND = Vector3.new(8, 0, 4)
WeatherConfig.RAIN_COLOR = Color3.fromRGB(170, 178, 194)
WeatherConfig.SPLASHES_PER_SECOND = 140
WeatherConfig.SPLASH_RADIUS = 70

-- Lightning (the server picks the moment so everyone sees the same strike) ------------------------
WeatherConfig.INDOOR_FLASH = 0.35      -- lightning is dimmer when you're under a roof
WeatherConfig.LIGHTNING_MIN_GAP = 14    -- seconds between strikes
WeatherConfig.LIGHTNING_MAX_GAP = 32
WeatherConfig.THUNDER_DELAY = { 0.4, 2.2 } -- seconds after the flash

-- Sounds: paste Roblox audio asset ids here (e.g. "rbxassetid://1234567") from the
-- Creator Store (Toolbox > Audio, search "rain loop" and "thunder"). Empty = silent.
WeatherConfig.RAIN_SOUND_ID = ""
WeatherConfig.RAIN_VOLUME = 0.45
WeatherConfig.THUNDER_SOUND_ID = ""
WeatherConfig.THUNDER_VOLUME = 0.8

return WeatherConfig
