-- AUTOMATIKUSAN GENERÁLT: python tools/voxel/export_luau.py (forrás: assets/models/roblox_ids.json).
-- Ne szerkeszd kézzel. A modelleket a tools/voxel generátor készíti (Voxel biblia), a Roblox importer
-- a modell elejét a mesh -Z oldalára forgatja (= a MeshPart LookVectorja).
-- Size: a fő mesh mérete. Bounds: az egész modell (minden rész) befoglaló doboza a fő mesh középpontjához
-- képest. Parts: külön meshek (Glow = Neon, Glass = átlátszó, Tint = a tartó színe, a többi a paletta textúra).
return table.freeze({
	Palette = "rbxassetid://124575206674915",
	Textures = table.freeze({
		ConveyorArrows = "rbxassetid://78733197494726",
		FloorTiles = "rbxassetid://92350485347990",
		PlatformTop = "rbxassetid://133012615728575",
		PlatformWall = "rbxassetid://126256082917329",
	}),
	Models = table.freeze({
		Board_Frame_Generation = table.freeze({
			Mesh = "rbxassetid://103217140601240",
			Size = Vector3.new(16, 9, 1.5),
			Bounds = table.freeze({ Min = Vector3.new(-8, -4.5, -0.75), Max = Vector3.new(8, 4.5, 0.75) }),
			Parts = table.freeze({}),
		}),
		Board_Frame_Rarity = table.freeze({
			Mesh = "rbxassetid://121042707332938",
			Size = Vector3.new(19.6, 4.8, 1),
			Bounds = table.freeze({ Min = Vector3.new(-9.8, -2.4, -0.5), Max = Vector3.new(9.8, 2.4, 0.5) }),
			Parts = table.freeze({}),
		}),
		Cash_Pallet = table.freeze({
			Mesh = "rbxassetid://88005535822505",
			Size = Vector3.new(7, 2, 7),
			Bounds = table.freeze({ Min = Vector3.new(-3.5, -1, -3.5), Max = Vector3.new(3.5, 1, 3.5) }),
			Parts = table.freeze({}),
		}),
		ChefRest_Rug = table.freeze({
			Mesh = "rbxassetid://118094096101552",
			Size = Vector3.new(12, 0.75, 12.5),
			Bounds = table.freeze({ Min = Vector3.new(-6, -0.375, -6.25), Max = Vector3.new(6, 0.375, 6.25) }),
			Parts = table.freeze({}),
		}),
		Chef_Arm = table.freeze({
			Mesh = "rbxassetid://132755560401377",
			Size = Vector3.new(0.75, 2, 0.75),
			Bounds = table.freeze({ Min = Vector3.new(-0.375, -1, -0.375), Max = Vector3.new(0.375, 1, 0.375) }),
			Parts = table.freeze({}),
		}),
		Chef_Hat = table.freeze({
			Mesh = "rbxassetid://108765873593213",
			Size = Vector3.new(2, 1.625, 2),
			Bounds = table.freeze({ Min = Vector3.new(-1, -0.812, -1), Max = Vector3.new(1, 0.812, 1) }),
			Parts = table.freeze({}),
		}),
		Chef_Head = table.freeze({
			Mesh = "rbxassetid://108599826846430",
			Size = Vector3.new(2, 1.5, 1.625),
			Bounds = table.freeze({ Min = Vector3.new(-1, -0.75, -0.812), Max = Vector3.new(1, 0.75, 0.812) }),
			Parts = table.freeze({}),
		}),
		Chef_Leg = table.freeze({
			Mesh = "rbxassetid://89689080516088",
			Size = Vector3.new(0.875, 2, 1),
			Bounds = table.freeze({ Min = Vector3.new(-0.438, -1, -0.5), Max = Vector3.new(0.438, 1, 0.5) }),
			Parts = table.freeze({}),
		}),
		Chef_Torso = table.freeze({
			Mesh = "rbxassetid://131605544133857",
			Size = Vector3.new(2, 2, 1.25),
			Bounds = table.freeze({ Min = Vector3.new(-1, -1, -0.625), Max = Vector3.new(1, 1, 0.625) }),
			Parts = table.freeze({}),
		}),
		Collector_Tray = table.freeze({
			Mesh = "rbxassetid://119434899977503",
			Size = Vector3.new(10, 1, 7),
			Bounds = table.freeze({ Min = Vector3.new(-5, -0.5, -3.5), Max = Vector3.new(5, 0.5, 3.5) }),
			Parts = table.freeze({}),
		}),
		Conveyor_End = table.freeze({
			Mesh = "rbxassetid://85954633854081",
			Size = Vector3.new(3, 2, 4.25),
			Bounds = table.freeze({ Min = Vector3.new(-1.5, -1, -2.125), Max = Vector3.new(1.5, 1, 2.125) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Glow_N04",
					Mesh = "rbxassetid://138665125313427",
					Kind = "Glow",
					Offset = Vector3.new(1.5, 0.437, 0),
					Color = Color3.fromRGB(90, 217, 74),
				}),
			}),
		}),
		Conveyor_Junction = table.freeze({
			Mesh = "rbxassetid://72903995811828",
			Size = Vector3.new(4, 1.375, 4),
			Bounds = table.freeze({ Min = Vector3.new(-2, -0.688, -2), Max = Vector3.new(2, 0.688, 2) }),
			Parts = table.freeze({}),
		}),
		Conveyor_Spout = table.freeze({
			Mesh = "rbxassetid://98231813327450",
			Size = Vector3.new(4, 1.25, 4.25),
			Bounds = table.freeze({ Min = Vector3.new(-2, -0.625, -2.125), Max = Vector3.new(2, 0.625, 2.125) }),
			Parts = table.freeze({}),
		}),
		Conveyor_Straight = table.freeze({
			Mesh = "rbxassetid://100689726962932",
			Size = Vector3.new(4, 1.25, 4.25),
			Bounds = table.freeze({ Min = Vector3.new(-2, -0.625, -2.125), Max = Vector3.new(2, 0.625, 2.125) }),
			Parts = table.freeze({}),
		}),
		Counter_1_Stand = table.freeze({
			Mesh = "rbxassetid://117281536670643",
			Size = Vector3.new(16, 11, 3.8),
			Bounds = table.freeze({ Min = Vector3.new(-8, -5.5, -1.9), Max = Vector3.new(8, 5.5, 1.9) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Glow_N04",
					Mesh = "rbxassetid://139514019341920",
					Kind = "Glow",
					Offset = Vector3.new(-4.9, -0.6, -0.3),
					Color = Color3.fromRGB(90, 217, 74),
				}),
			}),
		}),
		Counter_2_Kiosk = table.freeze({
			Mesh = "rbxassetid://100021925501563",
			Size = Vector3.new(16, 10.2, 5),
			Bounds = table.freeze({ Min = Vector3.new(-8, -5.1, -2.5), Max = Vector3.new(8, 5.1, 2.5) }),
			Parts = table.freeze({}),
		}),
		Counter_3_Bistro = table.freeze({
			Mesh = "rbxassetid://76472355455787",
			Size = Vector3.new(16.4, 11.4, 4.2),
			Bounds = table.freeze({ Min = Vector3.new(-8.2, -5.7, -2.1), Max = Vector3.new(8.2, 5.7, 2.1) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Glow_E01",
					Mesh = "rbxassetid://100125236648519",
					Kind = "Glow",
					Offset = Vector3.new(-0.3, 0.9, 0),
					Color = Color3.fromRGB(255, 138, 30),
				}),
				table.freeze({
					Name = "Glow_S01",
					Mesh = "rbxassetid://101724803660140",
					Kind = "Glow",
					Offset = Vector3.new(-0.3, 0.8, 0),
					Color = Color3.fromRGB(255, 216, 74),
				}),
				table.freeze({
					Name = "Glass_G02",
					Mesh = "rbxassetid://106997755498098",
					Kind = "Glass",
					Offset = Vector3.new(0, -1.3, 0),
					Color = Color3.fromRGB(143, 208, 255),
				}),
			}),
		}),
		Counter_4_Cafe = table.freeze({
			Mesh = "rbxassetid://130174556241829",
			Size = Vector3.new(16, 11.6, 3),
			Bounds = table.freeze({ Min = Vector3.new(-8, -5.8, -1.5), Max = Vector3.new(8, 5.8, 1.5) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Glow_Y01",
					Mesh = "rbxassetid://104399776662794",
					Kind = "Glow",
					Offset = Vector3.new(0, 1.1, 0),
					Color = Color3.fromRGB(255, 246, 176),
				}),
			}),
		}),
		Counter_5_DriveIn = table.freeze({
			Mesh = "rbxassetid://90458030688013",
			Size = Vector3.new(16.4, 11, 3),
			Bounds = table.freeze({ Min = Vector3.new(-8.4, -5.5, -1.7), Max = Vector3.new(8.4, 8.7, 1.7) }),
			SpinPart = "Sign",
			Parts = table.freeze({
				table.freeze({
					Name = "Glow_N01",
					Mesh = "rbxassetid://87114988686196",
					Kind = "Glow",
					Offset = Vector3.new(0, 2.2, 0),
					Color = Color3.fromRGB(255, 74, 90),
				}),
				table.freeze({
					Name = "Glow_N05",
					Mesh = "rbxassetid://84282687956921",
					Kind = "Glow",
					Offset = Vector3.new(0, 3.1, 0),
					Color = Color3.fromRGB(74, 168, 255),
				}),
				table.freeze({
					Name = "Glow_Y01",
					Mesh = "rbxassetid://70813856021851",
					Kind = "Glow",
					Offset = Vector3.new(0, 3.2, 0),
					Color = Color3.fromRGB(255, 246, 176),
				}),
				table.freeze({
					Name = "Sign",
					Mesh = "rbxassetid://100916854281780",
					Kind = "Textured",
					Offset = Vector3.new(0.1, 7.1, 0),
				}),
			}),
		}),
		DropOff_Table = table.freeze({
			Mesh = "rbxassetid://86263297205182",
			Size = Vector3.new(10, 3, 4),
			Bounds = table.freeze({ Min = Vector3.new(-5, -1.5, -2), Max = Vector3.new(5, 1.5, 2) }),
			Parts = table.freeze({}),
		}),
		Egg_01_Breadcrumb = table.freeze({
			Mesh = "rbxassetid://98747104410574",
			Size = Vector3.new(4.4, 5.2, 4.4),
			Bounds = table.freeze({ Min = Vector3.new(-2.2, -2.6, -2.2), Max = Vector3.new(2.2, 2.6, 2.2) }),
			Parts = table.freeze({}),
		}),
		Egg_01_Breadcrumb_Open = table.freeze({
			Mesh = "rbxassetid://138741253493921",
			Size = Vector3.new(4.4, 3, 4.4),
			Bounds = table.freeze({ Min = Vector3.new(-2.2, -1.5, -2.2), Max = Vector3.new(2.2, 3.7, 2.2) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Top",
					Mesh = "rbxassetid://124789727562008",
					Kind = "Textured",
					Offset = Vector3.new(0, 2.3, 0),
				}),
			}),
		}),
		Egg_02_Spicy = table.freeze({
			Mesh = "rbxassetid://112917635762210",
			Size = Vector3.new(4, 5.6, 4),
			Bounds = table.freeze({ Min = Vector3.new(-2, -2.8, -2), Max = Vector3.new(2, 2.8, 2) }),
			Parts = table.freeze({}),
		}),
		Egg_02_Spicy_Open = table.freeze({
			Mesh = "rbxassetid://72023058412222",
			Size = Vector3.new(4, 3, 4),
			Bounds = table.freeze({ Min = Vector3.new(-2, -1.5, -2), Max = Vector3.new(2, 4.1, 2) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Top",
					Mesh = "rbxassetid://91354189159605",
					Kind = "Textured",
					Offset = Vector3.new(0, 2.5, 0),
				}),
			}),
		}),
		Egg_03_Garden = table.freeze({
			Mesh = "rbxassetid://133181688094898",
			Size = Vector3.new(4.4, 6.2, 4.2),
			Bounds = table.freeze({ Min = Vector3.new(-2.2, -3.1, -2.1), Max = Vector3.new(2.2, 3.1, 2.1) }),
			Parts = table.freeze({}),
		}),
		Egg_03_Garden_Open = table.freeze({
			Mesh = "rbxassetid://81266601102101",
			Size = Vector3.new(4.4, 3, 4.2),
			Bounds = table.freeze({ Min = Vector3.new(-2.2, -1.5, -2.1), Max = Vector3.new(2.2, 4.7, 2.1) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Top",
					Mesh = "rbxassetid://121141005885705",
					Kind = "Textured",
					Offset = Vector3.new(0.1, 2.8, 0.1),
				}),
			}),
		}),
		Egg_04_Grandma = table.freeze({
			Mesh = "rbxassetid://80338118992966",
			Size = Vector3.new(4.2, 5.2, 4.4),
			Bounds = table.freeze({ Min = Vector3.new(-2.1, -2.6, -2.2), Max = Vector3.new(2.1, 2.6, 2.2) }),
			Parts = table.freeze({}),
		}),
		Egg_04_Grandma_Open = table.freeze({
			Mesh = "rbxassetid://77362088675717",
			Size = Vector3.new(4.2, 3, 4.4),
			Bounds = table.freeze({ Min = Vector3.new(-2.1, -1.5, -2.2), Max = Vector3.new(2.1, 3.7, 2.2) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Top",
					Mesh = "rbxassetid://112399616838923",
					Kind = "Textured",
					Offset = Vector3.new(0.1, 2.3, 0.1),
				}),
			}),
		}),
		Egg_05_Golden = table.freeze({
			Mesh = "rbxassetid://95394610287587",
			Size = Vector3.new(4.4, 5.8, 4.4),
			Bounds = table.freeze({ Min = Vector3.new(-2.2, -2.9, -2.2), Max = Vector3.new(2.2, 2.9, 2.2) }),
			Parts = table.freeze({}),
		}),
		Egg_05_Golden_Open = table.freeze({
			Mesh = "rbxassetid://118195631099966",
			Size = Vector3.new(4.4, 3, 4.4),
			Bounds = table.freeze({ Min = Vector3.new(-2.2, -1.5, -2.2), Max = Vector3.new(2.2, 4.3, 2.2) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Top",
					Mesh = "rbxassetid://101800289933007",
					Kind = "Textured",
					Offset = Vector3.new(0, 2.6, 0),
				}),
			}),
		}),
		Merge_Pad = table.freeze({
			Mesh = "rbxassetid://114885422643785",
			Size = Vector3.new(8.5, 0.5, 8.5),
			Bounds = table.freeze({ Min = Vector3.new(-4.5, -0.25, -4.5), Max = Vector3.new(4.5, 0.25, 4.5) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Glow_N06",
					Mesh = "rbxassetid://101750338057926",
					Kind = "Glow",
					Offset = Vector3.new(0, -0.125, 0),
					Color = Color3.fromRGB(180, 90, 255),
				}),
			}),
		}),
		Oven_L01_RustyPot = table.freeze({
			Mesh = "rbxassetid://85607658487372",
			Size = Vector3.new(4.2, 3.45, 3),
			Bounds = table.freeze({ Min = Vector3.new(-2.1, -1.725, -1.5), Max = Vector3.new(2.1, 1.725, 1.5) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Glow_E02",
					Mesh = "rbxassetid://131834037462499",
					Kind = "Glow",
					Offset = Vector3.new(0.6, -0.675, 0),
					Color = Color3.fromRGB(58, 168, 255),
				}),
			}),
		}),
		Oven_L02_CampingStove = table.freeze({
			Mesh = "rbxassetid://93537242197751",
			Size = Vector3.new(4.5, 3, 3.3),
			Bounds = table.freeze({ Min = Vector3.new(-2.25, -1.5, -1.65), Max = Vector3.new(2.25, 1.5, 1.65) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Glow_E02",
					Mesh = "rbxassetid://93571830390925",
					Kind = "Glow",
					Offset = Vector3.new(-0.3, 0, 0.15),
					Color = Color3.fromRGB(58, 168, 255),
				}),
			}),
		}),
		Oven_L03_BrickOven = table.freeze({
			Mesh = "rbxassetid://123018131547866",
			Size = Vector3.new(4.8, 5.7, 4.05),
			Bounds = table.freeze({ Min = Vector3.new(-2.4, -2.85, -2.025), Max = Vector3.new(2.4, 2.85, 2.025) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Glow_E01",
					Mesh = "rbxassetid://100763386720921",
					Kind = "Glow",
					Offset = Vector3.new(0, -1.05, -0.9),
					Color = Color3.fromRGB(255, 138, 30),
				}),
				table.freeze({
					Name = "Glow_S06",
					Mesh = "rbxassetid://139758902964705",
					Kind = "Glow",
					Offset = Vector3.new(-0.075, -1.8, -0.9),
					Color = Color3.fromRGB(255, 178, 26),
				}),
			}),
		}),
		Oven_L04_SteelOven = table.freeze({
			Mesh = "rbxassetid://135175528304562",
			Size = Vector3.new(4.8, 4.2, 3.9),
			Bounds = table.freeze({ Min = Vector3.new(-2.4, -2.1, -1.95), Max = Vector3.new(2.4, 2.1, 1.95) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Glow_E01",
					Mesh = "rbxassetid://97588074689177",
					Kind = "Glow",
					Offset = Vector3.new(0.45, 0, -1.2),
					Color = Color3.fromRGB(255, 138, 30),
				}),
				table.freeze({
					Name = "Glass_G02",
					Mesh = "rbxassetid://81753267327482",
					Kind = "Glass",
					Offset = Vector3.new(0.45, 0, -1.575),
					Color = Color3.fromRGB(143, 208, 255),
				}),
			}),
		}),
		Oven_L05_GrandmasStove = table.freeze({
			Mesh = "rbxassetid://96243529651493",
			Size = Vector3.new(4.8, 4.8, 4.2),
			Bounds = table.freeze({ Min = Vector3.new(-2.4, -2.4, -2.1), Max = Vector3.new(2.4, 2.4, 2.1) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Glow_E01",
					Mesh = "rbxassetid://138698096784233",
					Kind = "Glow",
					Offset = Vector3.new(0, -0.825, -1.05),
					Color = Color3.fromRGB(255, 138, 30),
				}),
				table.freeze({
					Name = "Glass_G02",
					Mesh = "rbxassetid://139894234467567",
					Kind = "Glass",
					Offset = Vector3.new(0, -0.825, -1.575),
					Color = Color3.fromRGB(143, 208, 255),
				}),
			}),
		}),
		Oven_L06_OilFryer = table.freeze({
			Mesh = "rbxassetid://136314080030245",
			Size = Vector3.new(4.5, 3.75, 4.05),
			Bounds = table.freeze({ Min = Vector3.new(-2.25, -1.875, -2.025), Max = Vector3.new(2.25, 1.875, 2.025) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Glow_M09",
					Mesh = "rbxassetid://70504379887305",
					Kind = "Glow",
					Offset = Vector3.new(-0.075, 0.75, -1.65),
					Color = Color3.fromRGB(232, 50, 42),
				}),
			}),
		}),
		Oven_L07_IndustrialFryer = table.freeze({
			Mesh = "rbxassetid://81789832823586",
			Size = Vector3.new(5.7, 5.4, 4.2),
			Bounds = table.freeze({ Min = Vector3.new(-2.85, -2.7, -2.1), Max = Vector3.new(2.85, 2.7, 2.1) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Glow_E01",
					Mesh = "rbxassetid://101437460350354",
					Kind = "Glow",
					Offset = Vector3.new(0.525, -1.575, -1.875),
					Color = Color3.fromRGB(255, 138, 30),
				}),
			}),
		}),
		Oven_L08_CopperOven = table.freeze({
			Mesh = "rbxassetid://100798838192834",
			Size = Vector3.new(4.95, 5.7, 3.6),
			Bounds = table.freeze({ Min = Vector3.new(-2.475, -2.85, -1.8), Max = Vector3.new(2.475, 2.85, 1.8) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Glow_E01",
					Mesh = "rbxassetid://82164150168768",
					Kind = "Glow",
					Offset = Vector3.new(0.3, -0.75, -1.05),
					Color = Color3.fromRGB(255, 138, 30),
				}),
				table.freeze({
					Name = "Glass_G02",
					Mesh = "rbxassetid://118964677091579",
					Kind = "Glass",
					Offset = Vector3.new(0.3, -0.75, -1.425),
					Color = Color3.fromRGB(143, 208, 255),
				}),
			}),
		}),
		Oven_L09_GoldenFryer = table.freeze({
			Mesh = "rbxassetid://100749906642134",
			Size = Vector3.new(4.65, 3.75, 4.05),
			Bounds = table.freeze({ Min = Vector3.new(-2.325, -1.875, -2.025), Max = Vector3.new(2.325, 1.875, 2.025) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Glow_X02",
					Mesh = "rbxassetid://88040067569745",
					Kind = "Glow",
					Offset = Vector3.new(-0.075, 0.675, 0.45),
					Color = Color3.fromRGB(242, 194, 48),
				}),
				table.freeze({
					Name = "Glow_M09",
					Mesh = "rbxassetid://77132400522918",
					Kind = "Glow",
					Offset = Vector3.new(-0.15, 0.75, -1.65),
					Color = Color3.fromRGB(232, 50, 42),
				}),
			}),
		}),
		Oven_L10_DiamondFryer = table.freeze({
			Mesh = "rbxassetid://140392580417706",
			Size = Vector3.new(4.8, 5.7, 3.9),
			Bounds = table.freeze({ Min = Vector3.new(-2.4, -2.85, -1.95), Max = Vector3.new(2.4, 2.85, 1.95) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Glow_E02",
					Mesh = "rbxassetid://87140167969023",
					Kind = "Glow",
					Offset = Vector3.new(0.075, -0.75, -1.2),
					Color = Color3.fromRGB(58, 168, 255),
				}),
				table.freeze({
					Name = "Glass_X06",
					Mesh = "rbxassetid://107327320254158",
					Kind = "Glass",
					Offset = Vector3.new(0.075, -0.75, -1.575),
					Color = Color3.fromRGB(224, 250, 255),
				}),
			}),
		}),
		Oven_L11_VolcanoFryer = table.freeze({
			Mesh = "rbxassetid://114781153717399",
			Size = Vector3.new(5.1, 3.9, 4.05),
			Bounds = table.freeze({ Min = Vector3.new(-2.55, -1.95, -2.325), Max = Vector3.new(2.55, 1.95, 2.025) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Glow_E01",
					Mesh = "rbxassetid://86368863065118",
					Kind = "Glow",
					Offset = Vector3.new(0, 0, -0.225),
					Color = Color3.fromRGB(255, 138, 30),
				}),
				table.freeze({
					Name = "Glow_S06",
					Mesh = "rbxassetid://74950678236134",
					Kind = "Glow",
					Offset = Vector3.new(0.225, -0.225, -0.75),
					Color = Color3.fromRGB(255, 178, 26),
				}),
			}),
		}),
		Oven_L12_IceDragonOven = table.freeze({
			Mesh = "rbxassetid://90457926742216",
			Size = Vector3.new(4.8, 4.8, 4.2),
			Bounds = table.freeze({ Min = Vector3.new(-2.4, -2.4, -2.1), Max = Vector3.new(2.4, 2.4, 2.1) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Glow_N06",
					Mesh = "rbxassetid://135183943431158",
					Kind = "Glow",
					Offset = Vector3.new(0, -0.975, -0.9),
					Color = Color3.fromRGB(180, 90, 255),
				}),
				table.freeze({
					Name = "Glow_V01",
					Mesh = "rbxassetid://136809600989701",
					Kind = "Glow",
					Offset = Vector3.new(0, -0.975, -0.975),
					Color = Color3.fromRGB(224, 138, 255),
				}),
				table.freeze({
					Name = "Glow_N01",
					Mesh = "rbxassetid://92550313086078",
					Kind = "Glow",
					Offset = Vector3.new(0, 0.3, -1.575),
					Color = Color3.fromRGB(255, 74, 90),
				}),
			}),
		}),
		Oven_L13_SpaceFryer = table.freeze({
			Mesh = "rbxassetid://99120970517583",
			Size = Vector3.new(4.95, 4.05, 4.95),
			Bounds = table.freeze({ Min = Vector3.new(-2.475, -2.025, -2.475), Max = Vector3.new(2.475, 2.025, 2.475) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Glow_N04",
					Mesh = "rbxassetid://70670146909077",
					Kind = "Glow",
					Offset = Vector3.new(0, -0.45, 0),
					Color = Color3.fromRGB(90, 217, 74),
				}),
				table.freeze({
					Name = "Glow_E02",
					Mesh = "rbxassetid://72936125499653",
					Kind = "Glow",
					Offset = Vector3.new(0, -0.675, 0),
					Color = Color3.fromRGB(58, 168, 255),
				}),
				table.freeze({
					Name = "Glow_N05",
					Mesh = "rbxassetid://126724728264294",
					Kind = "Glow",
					Offset = Vector3.new(0, -0.45, 0),
					Color = Color3.fromRGB(74, 168, 255),
				}),
				table.freeze({
					Name = "Glass_G02",
					Mesh = "rbxassetid://82287757552984",
					Kind = "Glass",
					Offset = Vector3.new(0, 0.75, 0),
					Color = Color3.fromRGB(143, 208, 255),
				}),
			}),
		}),
		Oven_L14_QuantumTenderizer = table.freeze({
			Mesh = "rbxassetid://73844370186844",
			Size = Vector3.new(5.1, 3.9, 3.75),
			Bounds = table.freeze({ Min = Vector3.new(-2.55, -1.95, -1.875), Max = Vector3.new(2.55, 3.45, 1.875) }),
			SpinPart = "Mallet",
			Parts = table.freeze({
				table.freeze({
					Name = "Glow_N06",
					Mesh = "rbxassetid://126430409125560",
					Kind = "Glow",
					Offset = Vector3.new(0, 0.075, 0.075),
					Color = Color3.fromRGB(180, 90, 255),
				}),
				table.freeze({
					Name = "Glow_N05",
					Mesh = "rbxassetid://89326118076873",
					Kind = "Glow",
					Offset = Vector3.new(0.075, -0.15, -1.275),
					Color = Color3.fromRGB(74, 168, 255),
				}),
				table.freeze({
					Name = "Glow_V01",
					Mesh = "rbxassetid://133753720811631",
					Kind = "Glow",
					Offset = Vector3.new(0.075, -0.3, -1.35),
					Color = Color3.fromRGB(224, 138, 255),
				}),
				table.freeze({
					Name = "Mallet",
					Mesh = "rbxassetid://125653115256144",
					Kind = "Textured",
					Offset = Vector3.new(-0.375, 2.925, 0),
				}),
			}),
		}),
		Oven_L15_UltimateMachine = table.freeze({
			Mesh = "rbxassetid://120655069169258",
			Size = Vector3.new(6, 6.9, 4.5),
			Bounds = table.freeze({ Min = Vector3.new(-3, -3.45, -2.25), Max = Vector3.new(3, 3.45, 2.25) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Glow_X03",
					Mesh = "rbxassetid://90842547424551",
					Kind = "Glow",
					Offset = Vector3.new(0, -0.9, -1.2),
					Color = Color3.fromRGB(255, 233, 138),
				}),
				table.freeze({
					Name = "Glass_X06",
					Mesh = "rbxassetid://87635491779688",
					Kind = "Glass",
					Offset = Vector3.new(0, -0.9, -1.875),
					Color = Color3.fromRGB(224, 250, 255),
				}),
			}),
		}),
		Oven_Slot = table.freeze({
			Mesh = "rbxassetid://101367844525261",
			Size = Vector3.new(5.8, 0.4, 5.8),
			Bounds = table.freeze({ Min = Vector3.new(-2.9, -0.2, -2.9), Max = Vector3.new(2.9, 0.2, 2.9) }),
			Parts = table.freeze({}),
		}),
		Pad_Button = table.freeze({
			Mesh = "rbxassetid://93014299120041",
			Size = Vector3.new(6, 0.4, 6),
			Bounds = table.freeze({ Min = Vector3.new(-3, -0.2, -3), Max = Vector3.new(3, 0.4, 3) }),
			Parts = table.freeze({
				table.freeze({
					Name = "Tint",
					Mesh = "rbxassetid://109641752278087",
					Kind = "Tint",
					Offset = Vector3.new(0, 0.2, 0),
				}),
			}),
		}),
		Prop_Mallet = table.freeze({
			Mesh = "rbxassetid://111945733031608",
			Size = Vector3.new(2.7, 4.65, 1.2),
			Bounds = table.freeze({ Min = Vector3.new(-1.35, -2.325, -0.6), Max = Vector3.new(1.35, 2.325, 0.6) }),
			Pivot = "HandleBottom",
			Parts = table.freeze({}),
		}),
		Sign_Post = table.freeze({
			Mesh = "rbxassetid://136890475805642",
			Size = Vector3.new(5, 10.25, 1),
			Bounds = table.freeze({ Min = Vector3.new(-2.5, -5.125, -0.5), Max = Vector3.new(2.5, 5.125, 0.5) }),
			Parts = table.freeze({}),
		}),
	}),
	-- sütő szint -> modell
	Ovens = table.freeze({
		"Oven_L01_RustyPot", -- Lv1
		"Oven_L02_CampingStove", -- Lv2
		"Oven_L03_BrickOven", -- Lv3
		"Oven_L04_SteelOven", -- Lv4
		"Oven_L05_GrandmasStove", -- Lv5
		"Oven_L06_OilFryer", -- Lv6
		"Oven_L07_IndustrialFryer", -- Lv7
		"Oven_L08_CopperOven", -- Lv8
		"Oven_L09_GoldenFryer", -- Lv9
		"Oven_L10_DiamondFryer", -- Lv10
		"Oven_L11_VolcanoFryer", -- Lv11
		"Oven_L12_IceDragonOven", -- Lv12
		"Oven_L13_SpaceFryer", -- Lv13
		"Oven_L14_QuantumTenderizer", -- Lv14
		"Oven_L15_UltimateMachine", -- Lv15
	}),
	-- pult fokozat (Config.Sell.Counter.Stages) -> modell
	Counters = table.freeze({
		"Counter_1_Stand",
		"Counter_2_Kiosk",
		"Counter_3_Bistro",
		"Counter_4_Cafe",
		"Counter_5_DriveIn",
	}),
})
