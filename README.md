# Domain Zero Directory -- Domain Edge

![banner](banner.jpeg)

**Difficulty: Intermediate tier.** The third box of **Domain Zero
Directory**, a new 8-tier red-team game -- a separate ladder from
[The Halcyon Protocol](https://github.com/A3lxq?tab=repositories&q=synnefo-)
series, telling one escalating on-prem corporate red-team engagement
against the fictional "Meridian Systems" enterprise.

This box: a real Samba Active Directory Domain Controller
(`samba-tool domain provision`, genuine LDAP/LDAPS/Kerberos/SMB/DNS/RPC
protocols, `SYS_ADMIN`+`NET_ADMIN` capabilities only -- no
`--privileged` needed). The usernames leaked by this box's own
`reception` SMB share (`employee-list.txt`, with `it-policy.txt`
hinting at the weak-password pattern), combined with one weak
password, open a password-spraying foothold onto the domain; an
authenticated LDAPS bind then reads
Administrator's own `description` attribute -- a default AD ACL, no
privilege escalation needed at this tier -- for the remaining flags.
10 real flags, no decoys.

AS-REP Roasting was deliberately not used here: a pre-build spike
confirmed Samba's own internal KDC always enforces Kerberos pre-auth
regardless of the `UF_DONT_REQUIRE_PREAUTH` account flag, so that
technique doesn't actually work against this AD implementation.
Password spraying replaces it as this tier's foothold.

> "GHOST-0 was never closed. Whoever opened that ticket thought it was
> one account. It wasn't." — see [`STORY.md`](STORY.md) for the full
> case file.

## Running it

This box is built and provisioned per-team by
[ctf-orchestrator](https://github.com/A3lxq/CTF-orchestrator) (Docker
or Kubernetes backend) -- this repo holds the box's own source
(`docker/Dockerfile`, `docker/entrypoint.sh`, the per-team
`CTF_SECRET`/HMAC flag scheme) which the orchestrator pulls in as a git
submodule under its own
`boxes-src/domainzero-intermediate-domainedge/`.

To build and run it standalone for testing:
```bash
cd docker
docker build -t ctf-boxes/domainzero-intermediate-domainedge:latest .
docker run -d --cap-add SYS_ADMIN --cap-add NET_ADMIN \
    -e CTF_SECRET=<any-string> \
    -p 445:445 -p 139:139 -p 389:389 -p 636:636 -p 88:88 \
    -p 464:464 -p 53:53 -p 135:135 -p 3268:3268 -p 3269:3269 \
    ctf-boxes/domainzero-intermediate-domainedge:latest
```

Note the required `--cap-add SYS_ADMIN --cap-add NET_ADMIN` -- a plain
`docker run` without these will fail during the AD domain provision
step.

## More

- [`STORY.md`](STORY.md) — the in-universe case file
