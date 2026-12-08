class_name TitleCameraSpot
extends Resource
## Where a title backdrop scene's camera drifts from or to
## (TitleSceneData.camera_from, camera_to). Never written at runtime.

enum Anchor {
	ROAD,  ## the road tile `road` tiles before the gate
	VILLAGE,  ## `offset` tiles from the village centre
	WATER,  ## the deep water nearest the village
}

@export var anchor := Anchor.ROAD
@export var road := 0
@export var offset := Vector2i.ZERO
