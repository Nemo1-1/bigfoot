--!strict
-- Display copy follows docs/Механики.md; stats live in ItemConfig.
local items: { [string]: { string } } = {
	Revolver = {
		"Revolver",
		"30 damage   /   6 rounds   /   2× headshot",
	},
	AmmoPistol = {
		"Pistol Ammo",
		"+6 rounds   /   Revolver",
	},
	Shotgun = {
		"Hunting Shotgun",
		"120 damage   /   2 shells   /   Close range",
	},
	AmmoShotgun = {
		"Shotgun Ammo",
		"+2 shells   /   Shotgun",
	},
	ShotgunShell = { "Shotgun Shell", "+1 shell   /   Shotgun" },
	Knife = {
		"Hunting Knife",
		"18 damage   /   Fast swing",
	},
	Shovel = {
		"Shovel",
		"15 damage   /   3 parries   /   1s stun",
	},
	FlareGun = {
		"Flare Gun",
		"After the radio call, aim high from the tower roof and fire.",
	},
	FlashlightPro = {
		"High-Power Flashlight",
		"Wide beam   /   36 studs",
	},
	Battery = { "AA Battery", "Power for portable electronics" },
	WalkieTalkie = {
		"Walkie-Talkie",
		"Talk across the map. Bigfoot can hear nearby static.",
	},
	Camera = {
		"Camera",
		"Flash   /   2s blind   /   30% slower for 3s",
	},
	Camcorder = {
		"Camcorder",
		"Handheld video camera",
	},
	FirstAidKit = {
		"First Aid Kit",
		"+50 HP   /   5 seconds",
	},
	Bandage = { "Bandage", "+20 HP   /   3 seconds" },
	PepperSpray = {
		"Pepper Spray",
		"3 charges   /   4s blind   /   Close range",
	},
	FuelCan = {
		"Fuel Can",
		"Fuel for the truck or the tower generator",
	},
	CarBattery = {
		"Car Battery",
		"Truck   /   Connect under the hood",
	},
	Wheel = {
		"Wheel",
		"Truck   /   Two wheels required",
	},
	SteeringWheel = {
		"Steering Wheel",
		"Truck   /   Fit to the steering column",
	},
	SparkPlug = { "Spark Plug", "Truck   /   Install in the engine" },
	MotorOil = {
		"Motor Oil",
		"Truck   /   Top up under the hood",
	},
	BoltCutters = {
		"Bolt Cutters",
		"Heavy-duty chain cutters",
	},
	Radio = {
		"Radio Transmitter",
		"Radio tower   /   Send a distress call",
	},
	RadioBoard = {
		"Radio Circuit Board",
		"Radio tower   /   Repair the transmitter",
	},
	Antenna = {
		"Antenna",
		"Radio tower   /   Mount the antenna",
	},
	AntennaCable = {
		"Antenna Cable",
		"Radio tower   /   Connect the antenna",
	},
	FuseBox = {
		"Fuse Box",
		"Radio tower   /   Holds the power fuse",
	},
	BearTrap = { "Bear Trap", "30 damage   /   Holds Bigfoot for 4s" },
	SmokeGrenade = {
		"Smoke Grenade",
		"15 seconds of smoke cover",
	},
	DriveBelt = {
		"Drive Belt",
		"Truck   /   Fit around the engine pulleys",
	},
	StarterCord = {
		"Starter Cord",
		"Radio tower   /   Start the generator",
	},
	Microphone = {
		"Microphone",
		"Radio tower   /   Call for a rescue helicopter",
	},
	Fuse = { "Fuse", "Radio tower   /   Restore power at the fuse box" },
	IgnitionKey = {
		"Ignition Key",
		"Start the truck after repairs and refueling.",
	},
	MasterKey = {
		"Master Key",
		"Press E at a locked door or cage. Works from any slot.",
	},
}
return items
