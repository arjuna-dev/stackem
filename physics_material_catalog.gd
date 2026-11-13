class_name StackEmPhysicsMaterials
extends RefCounted

# Representative midpoint densities in kg/m3. Liquids are intentionally omitted.
const MATERIALS = [
	{"name": "Silica aerogel", "density": 75.0},
	{"name": "Fresh powder snow", "density": 65.0},
	{"name": "Expanded polystyrene", "density": 32.0},
	{"name": "Polyurethane foam", "density": 65.0},
	{"name": "Cork foam", "density": 115.0},
	{"name": "Balsa wood", "density": 175.0},
	{"name": "Natural cork", "density": 185.0},
	{"name": "Charcoal", "density": 350.0},
	{"name": "Bamboo", "density": 550.0},
	{"name": "Cedar", "density": 465.0},
	{"name": "Pine", "density": 475.0},
	{"name": "Pumice", "density": 700.0},
	{"name": "Mahogany", "density": 675.0},
	{"name": "Maple", "density": 675.0},
	{"name": "Oak", "density": 750.0},
	{"name": "Paper composite", "density": 950.0},
	{"name": "Ebony", "density": 1075.0},
	{"name": "Beeswax", "density": 960.0},
	{"name": "Paraffin wax", "density": 905.0},
	{"name": "Ice", "density": 917.0},
	{"name": "Polypropylene", "density": 900.0},
	{"name": "Polyethylene", "density": 930.0},
	{"name": "Natural rubber", "density": 1035.0},
	{"name": "ABS plastic", "density": 1040.0},
	{"name": "Silicone rubber", "density": 1175.0},
	{"name": "Nylon", "density": 1140.0},
	{"name": "Acrylic", "density": 1180.0},
	{"name": "Polycarbonate", "density": 1200.0},
	{"name": "PLA", "density": 1240.0},
	{"name": "PET", "density": 1380.0},
	{"name": "PVC", "density": 1355.0},
	{"name": "Leather", "density": 980.0},
	{"name": "Dense cartilage", "density": 1100.0},
	{"name": "Bone", "density": 1850.0},
	{"name": "Ivory", "density": 1800.0},
	{"name": "Dry soil", "density": 1400.0},
	{"name": "Packed sand", "density": 1750.0},
	{"name": "Coal", "density": 1300.0},
	{"name": "Clay brick", "density": 1900.0},
	{"name": "Magnesium", "density": 1740.0},
	{"name": "Table salt crystal", "density": 2160.0},
	{"name": "Graphite", "density": 2260.0},
	{"name": "Limestone", "density": 2430.0},
	{"name": "Gypsum", "density": 2260.0},
	{"name": "Concrete", "density": 2400.0},
	{"name": "Porcelain", "density": 2400.0},
	{"name": "Glass", "density": 2600.0},
	{"name": "Quartz", "density": 2650.0},
	{"name": "Marble", "density": 2700.0},
	{"name": "Granite", "density": 2700.0},
	{"name": "Aluminum oxide ceramic", "density": 3900.0},
	{"name": "Basalt", "density": 2900.0},
	{"name": "Diamond", "density": 3510.0},
	{"name": "Zirconia ceramic", "density": 5850.0},
	{"name": "Aluminum", "density": 2700.0},
	{"name": "Titanium", "density": 4500.0},
	{"name": "Vanadium", "density": 6110.0},
	{"name": "Cast iron", "density": 7300.0},
	{"name": "Zinc", "density": 7130.0},
	{"name": "Tin", "density": 7310.0},
	{"name": "Chromium", "density": 7190.0},
	{"name": "Steel", "density": 7850.0},
	{"name": "Stainless steel", "density": 7750.0},
	{"name": "Brass", "density": 8550.0},
	{"name": "Bronze", "density": 8800.0},
	{"name": "Cobalt", "density": 8900.0},
	{"name": "Nickel", "density": 8900.0},
	{"name": "Copper", "density": 8960.0},
	{"name": "Bismuth", "density": 9780.0},
	{"name": "Molybdenum", "density": 10280.0},
	{"name": "Silver", "density": 10490.0},
	{"name": "Lead", "density": 11340.0},
	{"name": "Rhodium", "density": 12410.0},
	{"name": "Tungsten carbide", "density": 14500.0},
	{"name": "Tantalum", "density": 16650.0},
	{"name": "Uranium", "density": 19050.0},
	{"name": "Tungsten", "density": 19300.0},
	{"name": "Gold", "density": 19320.0},
	{"name": "Platinum", "density": 21450.0},
	{"name": "Iridium", "density": 22560.0},
	{"name": "Osmium", "density": 22590.0},
]

# Experimental extremes intentionally excluded from the runtime dropdown:
# Hollow vacuum crystal: 5-50 kg/m3
# Cloud glass: 20 kg/m3
# Compressed foam metal: 300-1500 kg/m3
# Lead cored wood: custom density and offset center of mass
# Hollow tungsten shell: custom shell volume
# Liquid core stone: custom moving center of mass
# Gravity crystal: 50,000 kg/m3
# Dark matter stone: 1,000,000 kg/m3
# White dwarf matter: 1,000,000,000 kg/m3
# Neutronium: 100,000,000,000,000,000 kg/m3
# Negative mass crystal: negative game mass only
# Density shifting alloy: variable density
# Directional gravity mineral: center of mass moves toward one face
# Hollow shell with roaming core: dynamic center of mass
# Magnetic iron composite: normal density plus attraction
# Superfluid core: internal mass continues moving
# Phase changing wax: variable density after cooling
# Expanding foam: falling density while growing
# Collapsing star fragment: rising density


static func density_for(material_name: String) -> float:
	for material in MATERIALS:
		if material.name == material_name:
			return material.density
	return 1040.0
