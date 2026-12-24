extends RefCounted
## Optical response to work sampled at solid interfaces. Only matter
## that has a loose, abrasion-prone surface can produce free fines.
const FINISH := {
	"rock": {"cool":0.,"powder":1.,"grit":1.,"mark":1.},
	"water":{"cool":1.,"powder":.49,"grit":.72,"mark":.74},
	"ice":  {"cool":1.,"powder":.49,"grit":.72,"mark":.74},
	"metal":{"cool":.38,"powder":0.,"grit":0.,"mark":.31}
}


static func rubbing(hit: Dictionary) -> float:
	# Static friction may carry a load with no macroscopic slip.
	return hit.rub_j*smoothstep(.042,.38,hit.slip.length())


static func crushing(hit: Dictionary) -> float:
	var work: float = hit.impact_j
	return work*smoothstep(.19,.81,2.*work/maxf(.00001,hit.normal_ns))


static func scatter(hit: Dictionary) -> float:
	return (2.1*crushing(hit)+rubbing(hit))*(1.-.88*hit.wet)
