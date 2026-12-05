class_name ZoneArt
extends Resource
## One art of a zone's tree or decoration mix (ZoneData.tree_mix, decor_mix)
## and its weight. A mix is a list: the generator picks along it in order, so
## the order is part of the map a seed makes.

## The prop's art name ("tree_oak_1").
@export var art := ""
## Its share of the mix, relative to the others.
@export var weight := 1.0
