class_name BuildQueueData
extends Resource
## The build queue's buckets, in priority order (Construction.bucket;
## docs/village-design.md). Values in data/build_queue/build_queue.tres: the
## numbers of every table are in data/, single tunable values in config.gd.
## Never written at runtime.

const PATH := "res://data/build_queue/build_queue.tres"

## Earlier buckets first; the last should take anything ("*").
@export var buckets: Array[BuildBucket] = []

static var _data: BuildQueueData


## The game's build queue data (data/build_queue/build_queue.tres).
static func instance() -> BuildQueueData:
	if _data == null:
		_data = load(PATH)
	return _data
