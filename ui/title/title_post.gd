class_name TitlePost
extends Resource
## Something standing in a title backdrop scene (TitleSceneData.posts), ready
## before it starts. Never written at runtime.

## A building kind. A village piece (the wall tower) is not built: the scene
## takes the village's one nearest the road's gate.
@export var kind := &""
## By the road, from x to y road tiles before the gate (where woods close in
## there, a little further along or a few tiles off it); not for a shore post
## or the wall tower.
@export var at := Vector2i.ZERO
## By the water nearest the village instead.
@export var shore := false
## Its level (towers, barracks); 0: as built.
@export var level := 0
## Its units, ready on it (barracks: one per bench).
@export var units: Array[TitlePostUnit] = []
## A construction site the builders work on instead.
@export var site := false
