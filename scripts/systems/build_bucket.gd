class_name BuildBucket
extends Resource
## One rank of the build queue (Construction.bucket; docs/village-design.md):
## a job goes to the first bucket of BuildQueueData.buckets that lists both
## its job and its building's kind. Never written at runtime.

## Job types (Construction.job_type: "build", "repair", "upgrade",
## "teardown"); "*" for any.
@export var jobs: Array[String] = []
## Building kinds; "*" for any.
@export var kinds: Array[StringName] = []
## Only the town hall's repair during its last stand (everyone goes).
@export var last_stand := false


## Does this bucket take a `job` on a building of `kind`?
func takes(job: String, kind: StringName) -> bool:
	return (job in jobs or "*" in jobs) and (kind in kinds or "*" in kinds)
