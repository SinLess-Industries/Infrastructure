# NetBox background job recovery
Use staging only. Apply the first Namespace document, generate three random
values for a Secret named queue-auth (keys password, db, django), and apply
fixture.yaml. Run scripts/check-staging-netbox-queue.sh from the repo root.
The drill queues NetBox's built-in housekeeping job with no worker running,
replaces the Valkey pod on the same Longhorn volume, then starts an RQ worker
and verifies the same job ID completes in the isolated PostgreSQL database.
The isolated deployment disables NetBox's census and release checks.
After the drill, clean up only the netbox-queue-check namespace and its claim.
This does not modify the existing NetBox release or test in-flight job replay.
