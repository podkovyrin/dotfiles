# tart-ci-runner

`tart-ci-runner` runs GitHub Actions jobs of `dotkit-framework/dotkit` in disposable Tart VMs. Each VM runs one job and is then deleted. Workflows select these runners with the label `dotkit-tart`.

## How it works

`tart-ci-runner serve` runs in two per-user launchd agents. Each slot runs one disposable clone with 4 vCPUs and 10 GiB of RAM (20 GiB across both). Both advertise the same GitHub label. Slot 1 prepares the shared base and archive; slot 2 reads them. Each slot has a separate lock, VM prefix, runner prefix and log.

1. `tart-ci prepare` makes sure that the local base VM exists. Tart pulls the pinned image only once.
2. The pinned `actions/runner` archive is downloaded once to `~/Library/Caches/dotkit-tart-ci/runner/`. Its SHA-256 is checked after the download and again before each job. The version and hash are constants in the script (`RUNNER_VERSION`, `RUNNER_SHA256`).
3. Runner VMs that a crash left behind (`tart-ci-job-ghr-*`) are torn down. If one cannot be deleted, no new VM starts.
4. `tart-ci run ghr-<id> -- tart-ci-runner _job ghr-<id>` clones the base and boots it under softnet. Then the job command does these steps on the host:
   1. It waits for the Tart Guest Agent and streams the runner archive into the guest with `tart exec`.
   1. If the mise seed is ready, it streams the seed into the guest with `tart exec` (see [mise seed](#mise-seed)).
   2. It reads the token from the login keychain.
   3. It reads the fork PR approval policy of the repository. If the policy is not `all_external_contributors`, it stops before it registers a runner.
   4. It deletes stale runners of this host. These are runners whose names start with `<prefix>-ghr-` and that are offline and not busy.
   5. It requests a just-in-time (JIT) configuration for one ephemeral runner.
   6. It starts `run.sh --jitconfig` in the guest. The guest reads the JIT configuration from standard input.
5. The runner takes one job and exits. Then `tart-ci` deletes the VM, and the loop starts the next VM.

While no job is queued, one VM waits with an idle runner and the host sends no requests to GitHub. Each job uses one GET for the policy, one GET for the runner list, one POST for the JIT configuration, and a DELETE for each stale runner.

## mise seed

The host gives each guest the Nix closure of its own mise as a file binary cache, so a job can install mise without a download. The guest image has no `/nix` and no Nix when it starts.

Guest contract: before the runner registers, `/var/tmp/dotkit-mise-seed` contains a complete Nix file binary cache (`nix-cache-info`, `<hash>.narinfo`, `nar/*.nar.xz`) for the closure of the host mise, or the directory does not exist. A job uses it as `file:///var/tmp/dotkit-mise-seed`. Paths from `cache.nixos.org` keep their signatures. A mise that the host built itself has no signature, so the consumer must accept unsigned paths from this one cache. The seed is optional: a job must work without it.

How the host makes the seed:

1. It resolves `/etc/profiles/per-user/<login>/bin/mise` (installed by `dotkit apply`) to `/nix/store/<hash>-mise-<version>/bin/mise`. Other targets, such as a `.drv` file or a path outside `/nix/store`, give no seed. `nix-store --check-validity` must accept the store path.
2. `nix copy --option substitute false --to file://...` exports the closure from the local store. The host never evaluates an expression from a PR and never builds or downloads anything for the seed.
3. The host packs the cache into one tar and renames the tar to `~/Library/Caches/dotkit-tart-ci/mise-seed/<hash>-mise-<version>.tar`. The rename is atomic, so a slot sees a complete seed or no seed. Seeds of older store paths are then deleted.

The export runs once per store path. The first export takes some minutes. Each slot starts the export in the background (`tart-ci-runner seed-mise`) when the seed is missing and does not wait for it. Jobs that start before it is ready run without the seed. A lock in the seed directory lets only one export run at a time across both slots. An export that crashed leaves a stale lock and a `.export.<pid>` directory, and the next export removes them.

If the seed is missing, the export fails, or the copy into the guest fails, the controller logs the problem and the job continues. The guest gets no host mount, no Nix daemon socket and no credential for the seed: it gets a tar on standard input.

## Security model

- The guest gets only the public runner archive and the JIT configuration of its one job. The token stays on the host: it goes to `curl` on standard input, never in argv or in the environment. The JIT configuration goes to the guest on standard input. `tart exec` uses the control socket of the VM, so the guest needs no SSH, password, or key.
- If the policy check gets HTTP 401 or 404, a 403 that is not a rate limit, or a policy other than `all_external_contributors`, the controller exits with status 78 and registers no runner. `serve` then stops and exits with status 0, so launchd does not restart it. Network errors, 5xx responses, and rate limits cause a retry with backoff (30 s, doubling up to 15 min).
- The exit status of the guest runner never stops the service: the job command reports every guest failure as status 1.
- `TART_CI_RUNNER_MAX_SECONDS` (default 86400) limits how long one VM can live, idle or busy. When the limit passes, the controller stops the job and tears down the VM.
- Each slot has its own lock. Slot 1 cleans up `tart-ci-job-ghr-*`; slot 2 cleans up `tart-ci-job-ghr2-*`. Neither can reap the other's jobs.

Known gaps:

- The policy is checked before each registration, not while a runner waits. If someone changes the policy while a VM is idle, that runner can still take one job. `TART_CI_RUNNER_MAX_SECONDS` limits this window.
- The only permission that lets a token register repository runners is "Administration: write". That permission also lets the token change other settings of the repository. Keep the token on this host and give it a short expiry.

## Credential

Create a fine-grained personal access token:

1. Open <https://github.com/settings/personal-access-tokens/new>.
2. Set **Resource owner** to `dotkit-framework`. The organization must allow fine-grained tokens and can require an owner to approve the token.
3. Set **Expiration** to 90 days or less.
4. Under **Repository access**, select **Only select repositories**, then `dotkit-framework/dotkit`.
5. Under **Repository permissions**, set **Administration** to **Read and write**. GitHub adds **Metadata: Read** automatically. Do not grant other permissions.

This permission covers all four endpoints that the controller uses:

| Endpoint | Access |
|---|---|
| `GET /repos/{owner}/{repo}/actions/permissions/fork-pr-contributor-approval` | read |
| `GET /repos/{owner}/{repo}/actions/runners` | read |
| `POST /repos/{owner}/{repo}/actions/runners/generate-jitconfig` | write |
| `DELETE /repos/{owner}/{repo}/actions/runners/{runner_id}` | write |

Store the token in the login keychain. `-w` as the last option makes `security` prompt for the token, so the token does not go into the shell history. `-T /usr/bin/security` lets the launchd agent read the token without a prompt.

```sh
security add-generic-password -U -s dotkit-tart-ci-runner -a dotkit-framework/dotkit -T /usr/bin/security -w
```

Do a read-only check of the token and the policy:

```sh
cd ~/.dotfiles/extras/tart-ci
./tart-ci-runner check
```

To rotate the token, run the same `add-generic-password` command with the new token. Then revoke the old token on GitHub.

## launchd agent

The agent must run in the GUI session (`LimitLoadToSessionType` is `Aqua`), because the login keychain and Tart need it. `print-plist` writes a plist with this `PATH`:

```
/Library/DotkitTartCI/bin                 root-owned softnet
/etc/profiles/per-user/<login>/bin        tart from dotkit apply (nix/packages.txt)
$HOME/.nix-profile/bin                    tart, other Nix installs
/run/current-system/sw/bin                bash, jq
/usr/bin:/bin:/usr/sbin:/sbin
```

To install the agent:

```sh
cd ~/.dotfiles/extras/tart-ci
mkdir -p ~/Library/LaunchAgents
./tart-ci-runner print-plist > ~/Library/LaunchAgents/dotkit.tart-ci-runner.plist
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/dotkit.tart-ci-runner.plist
```

For an upgrade, wait for the existing runner to become idle and unload its service before loading the new slot 1 plist. Start slot 1 before slot 2. To enable slot 2:

```sh
TART_CI_SLOT=2 ./tart-ci-runner print-plist > ~/Library/LaunchAgents/dotkit.tart-ci-runner-2.plist
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/dotkit.tart-ci-runner-2.plist
```

The logs are `~/Library/Logs/dotkit-tart-ci-runner.log` and `~/Library/Logs/dotkit-tart-ci-runner-2.log`. To return to one worker, unload slot 2 with `launchctl bootout gui/$(id -u)/dotkit.tart-ci-runner-2` and remove its plist from `~/Library/LaunchAgents`. After a refusal, fix the cause, then run `launchctl kickstart -k gui/$(id -u)/dotkit.tart-ci-runner`. To stop the agent, run `launchctl bootout gui/$(id -u)/dotkit.tart-ci-runner`. The agent then stops the current job and deletes its VM. launchd waits `ExitTimeOut` seconds for this.

## Other commands

| Command | Use |
|---|---|
| `once` | Runs one VM until its runner has run one job. Exits with 78 on a refusal. |
| `fetch-runner` | Downloads and verifies the runner archive. Needs no token. |
| `seed-mise` | Exports the mise seed now, if it is missing. Needs no token. |
| `reap` | Tears down `tart-ci-job-ghr-*` VMs. Takes the lock. |

## Settings

| Variable | Default |
|---|---|
| `TART_CI_RUNNER_PREFIX` | `tart-<short hostname>`. Each host needs its own prefix: stale-runner cleanup deletes only runners with this prefix. |
| `TART_CI_RUNNER_MAX_SECONDS` | `86400`. Set `0` to remove the limit. |
| `TART_CI_RUNNER_AGENT_WAIT_SECONDS` | `180` |
| `TART_CI_RUNNER_GRACE_SECONDS` | `120`. Time between TERM and KILL when the controller stops a job. |
| `TART_CI_RUNNER_CACHE_DIR` | `~/Library/Caches/dotkit-tart-ci/runner` |
| `TART_CI_MISE_SEED_DIR` | `~/Library/Caches/dotkit-tart-ci/mise-seed` |
| `TART_CI_STATE_DIR` | The state directory of `tart-ci`. |

## Updating the runner

GitHub stops accepting old runner versions. Before that happens, set `RUNNER_VERSION` and `RUNNER_SHA256` to a new release. The release notes of `actions/runner` list the SHA-256 of `actions-runner-osx-arm64-<version>.tar.gz`.

## Tests

`test/run-runner-tests` uses stub Tart, curl, security, shasum, realpath, nix, and nix-store. It needs no VM, network, keychain, token, or Nix store.
