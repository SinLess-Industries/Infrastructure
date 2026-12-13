# Valkey queue restart drill
This disposable staging fixture uses NetBox's pinned Valkey image. It tests
the queue primitive, not NetBox's job runner. The persistence-off control
mirrors NetBox's current durability settings. The comparison enables AOF
on a test-only Longhorn volume and verifies the queued job is consumed and
acknowledged by a separate worker after the Valkey pod is replaced.
Use admin@k8s-staging only. Create namespace valkey-check using the first
document of fixture.yaml. Create a random queue-auth Secret with key password
in that namespace (never commit it), then apply the fixture and run
scripts/check-staging-valkey.sh. After completion, delete the disposable
namespace, which also deletes the test claim. No NetBox changes are needed.
