--!strict
-- Display copy follows docs/Механики.md; stats live in ItemConfig.
local items: { [string]: { string } } = {
	Revolver = {
		"Revolver",
		"Weapon. Deals 30 damage per shot. Load up to 6 pistol rounds. Headshots deal double damage.",
	},
	AmmoPistol = {
		"Pistol Ammo",
		"Ammunition. Six rounds for the revolver. One box fills an empty cylinder.",
	},
	Shotgun = {
		"Hunting Shotgun",
		"Weapon. Deals 120 damage per shot. Holds 2 shotgun shells. Save a shot for close range.",
	},
	AmmoShotgun = {
		"Shotgun Ammo",
		"Ammunition. Two shells for the hunting shotgun. Enough to load both barrels.",
	},
	ShotgunShell = { "Shotgun Shell", "Ammunition. A single round for the hunting shotgun." },
	Knife = {
		"Hunting Knife",
		"Melee weapon. Deals 18 damage per strike. Swings faster than the shovel.",
	},
	Shovel = {
		"Shovel",
		"Melee weapon. Deals 15 damage. A parry stuns Bigfoot for 1 second. Breaks after 3 parries.",
	},
	FlareGun = {
		"Flare Gun",
		"Signal equipment. After the distress call, aim high from the top of the radio tower and press E.",
	},
	FlashlightPro = {
		"High-Power Flashlight",
		"Equipment. Casts a wider beam than the standard flashlight. Reaches 36 studs.",
	},
	Battery = { "AA Battery", "Power supply. A small cell for portable electronics." },
	WalkieTalkie = {
		"Walkie-Talkie",
		"Equipment. Talk to other radio users across the map. Bigfoot can hear the static up close.",
	},
	Camera = {
		"Camera",
		"Equipment. The flash blinds Bigfoot for 2 seconds and slows him by 30% for 3 seconds.",
	},
	Camcorder = {
		"Camcorder",
		"Recording equipment. A handheld video camera for documenting Bigfoot sightings.",
	},
	FirstAidKit = {
		"First Aid Kit",
		"Equipment. Treat serious wounds to recover 50 HP over 5 seconds.",
	},
	Bandage = { "Bandage", "Equipment. Wrap a minor wound to recover 20 HP over 3 seconds." },
	PepperSpray = {
		"Pepper Spray",
		"Defense equipment. Blinds Bigfoot for 4 seconds at close range. Holds 3 charges.",
	},
	FuelCan = {
		"Fuel Can",
		"Fuel. Fill the truck or power the radio tower generator. Both escape routes need fuel.",
	},
	CarBattery = {
		"Car Battery",
		"Material. Connect it under the truck hood to power the starter.",
	},
	Wheel = {
		"Wheel",
		"Material. Fit it to the truck. You need two wheels before you can drive out.",
	},
	SteeringWheel = {
		"Steering Wheel",
		"Material. Fit it to the steering column inside the truck so you can steer.",
	},
	SparkPlug = { "Spark Plug", "Material. Install it in the truck engine to ignite the fuel." },
	MotorOil = {
		"Motor Oil",
		"Material. Top up the oil under the truck hood before starting the engine.",
	},
	BoltCutters = {
		"Bolt Cutters",
		"Tool. Cut the chains on the shed and the supply crate. Can be used more than once.",
	},
	Radio = {
		"Radio Transmitter",
		"Rescue equipment. The transmitter at the radio tower sends the helicopter distress call.",
	},
	RadioBoard = {
		"Radio Circuit Board",
		"Material. Install this board in the tower radio to restore its circuitry.",
	},
	Antenna = {
		"Antenna",
		"Material. Mount it at the radio tower so the distress call can reach the helicopter.",
	},
	AntennaCable = {
		"Antenna Cable",
		"Material. Connect the tower radio to its antenna to carry the signal.",
	},
	FuseBox = {
		"Fuse Box",
		"Electrical equipment. Holds the fuse that protects the radio tower power circuit.",
	},
	BearTrap = { "Bear Trap", "Trap. Catches Bigfoot for 4 seconds and deals 30 damage." },
	Net = {
		"Net",
		"Trap. Hang it from a tree or a wall. It drops on Bigfoot and holds him for 6 seconds.",
	},
	BangGun = {
		"BANG Gun",
		"Weapon. A spring-loaded fist. Knocks Bigfoot back 15 studs and stuns him for 3 seconds.",
	},
	SmokeGrenade = {
		"Smoke Grenade",
		"Defense equipment. Blocks Bigfoot’s view for 15 seconds. Use the cover to escape.",
	},
	DriveBelt = {
		"Drive Belt",
		"Material. Fit it around the pulleys under the truck hood to restore the belt drive.",
	},
	StarterCord = {
		"Starter Cord",
		"Material. Attach it to the radio tower generator so you can pull the engine to life.",
	},
	Microphone = {
		"Microphone",
		"Material. Plug it into the tower radio to call for a rescue helicopter.",
	},
	Fuse = { "Fuse", "Material. Insert it in the fuse box at the radio tower to restore power." },
	IgnitionKey = {
		"Ignition Key",
		"Vehicle key. Start the truck once the repairs are complete and the tank has fuel.",
	},
	MasterKey = {
		"Master Key",
		"Unlocks doors and cages. Keep it in any slot and press E at the lock.",
	},
}
return items
