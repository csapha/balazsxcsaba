-- Az ég és a világ színei (playteszt 2026-12-17: a pálya fakó / egyszínű volt, és nem voltak felhők).
--   * Lighting: a szerver állítja be induláskor (Lib/IslandBuilder), így nem a place fájltól függ.
--     A place alap szürke Atmosphere-je (Density 0,3) mosta ki a színeket: itt halványkék és ritkább.
--   * Grade: ColorCorrectionEffect a Lightingban ("WorldGrade"): telítettség + kontraszt az egész képre.
--   * Skybox: Creator Store égbolt képek. A Roblox dinamikus felhői (Clouds) pixelesek voltak, nincsenek.
return table.freeze({
	Lighting = table.freeze({
		Brightness = 2.3,
		-- az égbolt képe is világít (környezeti fény): az új, világos égbolttal túl fényes lett, ezért visszavéve
		EnvironmentDiffuseScale = 0.5,
		EnvironmentSpecularScale = 0.3,
		ClockTime = 14.5,
		GeographicLatitude = 28,
		Ambient = Color3.fromRGB(96, 104, 122),
		OutdoorAmbient = Color3.fromRGB(140, 152, 180),
		ColorShift_Top = Color3.fromRGB(255, 240, 205),
		ExposureCompensation = -0.28,
	}),
	Atmosphere = table.freeze({
		Density = 0.12,
		Offset = 0.1,
		Color = Color3.fromRGB(190, 224, 255),
		Decay = Color3.fromRGB(92, 150, 214),
		Glare = 0,
		Haze = 0, -- a pára eltakarná a festett felhőket a horizont felett
	}),
	-- a ragyogás (BloomEffect): a place alap értéke (Intensity 1, Size 24) a lámpák izzóit vakítóra fújta
	Bloom = table.freeze({
		Intensity = 0.2,
		Size = 12,
		Threshold = 2.6,
	}),
	-- a sziget lámpáinak izzója (nappal van: csak halványan világít) és a fényük
	Lamp = table.freeze({
		Color = Color3.fromRGB(236, 196, 96),
		LightBrightness = 0.35,
		LightRange = 12,
	}),
	Grade = table.freeze({
		Saturation = 0.22,
		Contrast = 0.12,
		Brightness = 0,
		TintColor = Color3.fromRGB(255, 252, 244),
	}),

	-- Creator Store égbolt (asset 10594688909, a felhasználó választotta 2026-12-17); csere: ezt a hat ID-t kell
	-- átírni. A saját festett égbolt (tools/sky/make_sky.py) tartalék: Ft 108789901241790, Bk 80706689185517,
	-- Lf 104323462446026, Rt 110976686656886, Up 95383694874888, Dn 131117174964655.
	Skybox = table.freeze({
		SkyboxFt = "rbxassetid://6295671136",
		SkyboxBk = "rbxassetid://6295671271",
		SkyboxLf = "rbxassetid://6295670996",
		SkyboxRt = "rbxassetid://6295671509",
		SkyboxUp = "rbxassetid://6295671667",
		SkyboxDn = "rbxassetid://6295671382",
		CelestialBodiesShown = false,
		StarCount = 0,
		SunAngularSize = 10,
	}),
})
