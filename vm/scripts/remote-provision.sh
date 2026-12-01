#!/usr/bin/env bash
# remote-provision.sh — runs INSIDE the guest (invoked by provision.sh
# over SSH as ctfbuilder, with sudo). Native build: a real Samba AD
# DC (samba-tool domain provision), no Docker anywhere -- a direct
# translation of this box's own docker/entrypoint.sh (see
# ctf-orchestrator/boxes-src/domainzero-intermediate-domainedge/docker/).
# Idempotent is NOT fully true here (samba-tool domain provision
# cannot be safely re-run against an already-provisioned domain) --
# this script is meant to run exactly once per fresh disk, same as
# the Docker entrypoint's own provisioning step.
#
# Flags are STATIC (release-secret-derived), same convention as every
# other Halcyon-series VM.
set -euo pipefail

: "${RELEASE_SECRET:?RELEASE_SECRET must be passed in (never hardcode it here -- this script is public)}"
export CTF_SECRET="$RELEASE_SECRET"

flag() { python3 /tmp/generate_flags.py "$1"; }

REALM="DOMAINZERO.LOCAL"
DOMAIN="DOMAINZERO"
ADMIN_BOOTSTRAP_PASSWORD="Pr0vis10n-Only-2024!"  # provisioning-only, never meant to be found by a player
WEAK_USER="r.chen"
WEAK_PASSWORD="Winter2026!"  # fixed/narrative -- the password-spray target, same for every team by design
ESCALATION_USER="svc-helpdesk-lead"
ESCALATION_PASSWORD="Triage-OnCall-2024!"  # fixed/narrative -- leaked via the hr-confidential share

DECOY_USERS=(j.alvarez p.natarajan m.webb d.kowalski s.okafor t.nguyen l.fischer a.bianchi \
             k.oyelaran b.santos c.wren h.park f.dubois n.ibrahim q.delgado v.sokolov \
             w.tremblay z.adeyemi y.lindqvist)
DECOY_PASSWORD="NotTheWeakOne#2026"

echo "[*] Stopping the package's own auto-started standalone smbd/nmbd/winbind =="
# apt's postinst for the samba package starts the classic standalone
# smbd/nmbd services automatically on install (a real VM runs
# systemd/apt postinst scripts, unlike the minimal Docker image this
# was translated from, which never had them running in the first
# place). These hold port 53/139/445 and collide with the real AD DC
# daemon's own embedded smbd -- confirmed directly: "smbd is already
# running... Failed to bind to 0.0.0.0:53" the first time this was
# built without this step.
sudo systemctl stop smbd nmbd winbind 2>/dev/null || true
sudo systemctl disable smbd nmbd winbind 2>/dev/null || true
sudo systemctl mask smbd nmbd winbind 2>/dev/null || true
sudo pkill -9 -f '/usr/sbin/smbd' 2>/dev/null || true
sudo pkill -9 -f '/usr/sbin/nmbd' 2>/dev/null || true
sudo rm -f /run/samba/smbd.pid /run/samba/nmbd.pid

echo "[*] Provisioning the DOMAINZERO domain..."
sudo rm -f /etc/samba/smb.conf  # the package's own default (standalone server role) conflicts with provision
sudo samba-tool domain provision \
    --use-rfc2307 \
    --realm="${REALM}" \
    --domain="${DOMAIN}" \
    --server-role=dc \
    --dns-backend=SAMBA_INTERNAL \
    --adminpass="${ADMIN_BOOTSTRAP_PASSWORD}" | sudo tee /tmp/provision.log >/dev/null

echo "[*] Creating domain accounts..."
for u in "${DECOY_USERS[@]}"; do
    sudo samba-tool user create "$u" "${DECOY_PASSWORD}" >/dev/null
done
sudo samba-tool user create "${WEAK_USER}" "${WEAK_PASSWORD}" >/dev/null
sudo samba-tool user create "${ESCALATION_USER}" "${ESCALATION_PASSWORD}" >/dev/null

echo "[*] Installing samba as a real systemd service (survives reboot) =="
sudo systemctl unmask samba-ad-dc 2>/dev/null || true
sudo systemctl enable samba-ad-dc
sudo systemctl start samba-ad-dc

echo "[*] Waiting for samba to come up (plain LDAP, then LDAPS once TLS certs are ready)..."
for i in $(seq 1 60); do
    if timeout 1 bash -c "echo > /dev/tcp/127.0.0.1/389" 2>/dev/null; then break; fi
    sleep 1
done
for i in $(seq 1 60); do
    if timeout 1 bash -c "echo > /dev/tcp/127.0.0.1/636" 2>/dev/null; then break; fi
    sleep 1
done
sleep 3

BASE_DN="DC=domainzero,DC=local"
ldap_set_description() {
    local cn="$1" value="$2"
    cat > /tmp/mod.ldif <<EOF
dn: CN=${cn},CN=Users,${BASE_DN}
changetype: modify
replace: description
description: ${value}
EOF
    LDAPTLS_REQCERT=never ldapmodify -x \
        -D "CN=Administrator,CN=Users,${BASE_DN}" -w "${ADMIN_BOOTSTRAP_PASSWORD}" \
        -H ldaps://127.0.0.1 -f /tmp/mod.ldif >/dev/null
}

echo "[*] Writing LDAP description attributes (flags 4, 9, 10) =="
ldap_set_description "${WEAK_USER}" "$(flag 4)"
ldap_set_description "${ESCALATION_USER}" "$(flag 9)"
ldap_set_description "Administrator" "$(flag 10)"

echo "[*] Custom file shares =="
sudo mkdir -p /srv/shares/reception /srv/shares/hr-confidential /srv/shares/it-admin-drop

sudo tee /srv/shares/reception/welcome.txt >/dev/null <<EOF
====================================================================
MERIDIAN SYSTEMS -- Domain Edge File Server
====================================================================
Internal reference material for the DOMAINZERO domain. If you can
read this anonymously, that part of the deployment is working as
documented (unfortunately).

Recon flag: $(flag 1)
====================================================================
EOF

{
  echo "DOMAINZERO -- Active employee usernames (uncontrolled copy)"
  echo "============================================================="
  for u in "${DECOY_USERS[@]}" "${WEAK_USER}"; do echo "$u"; done
  echo
  echo "Directory flag: $(flag 2)"
} | sudo tee /srv/shares/reception/employee-list.txt >/dev/null

sudo tee /srv/shares/reception/it-policy.txt >/dev/null <<EOF
DOMAINZERO -- Password Policy (draft, never finalized)
========================================================
Minimum length: 8 characters
Complexity: required

Policy flag: $(flag 3)

Known gap (flagged by IT, never fixed): the default password new
accounts are provisioned with follows the pattern
"<Season><Year>!" (e.g. "Winter2026!") and a lot of people never
change it. No account lockout policy is configured either, so this
is worth testing broadly rather than guessing at just one account.
EOF

sudo tee /srv/shares/hr-confidential/readme.txt >/dev/null <<EOF
HR Confidential -- domain-authenticated access only
=====================================================
If you can read this, you've authenticated as a real domain account.
Good work finding the weak seasonal password.

Restricted flag: $(flag 5)

See escalation-note.txt for the on-call escalation account details
(nobody rotated this one either).
EOF

sudo tee /srv/shares/hr-confidential/escalation-note.txt >/dev/null <<EOF
On-call escalation account
===========================
username: svc-helpdesk-lead
password: Triage-OnCall-2024!

This account has access to the it-admin-drop share. Treat it
carefully -- it's shared across the whole on-call rotation.

Flag: $(flag 6)
EOF

sudo tee /srv/shares/it-admin-drop/readme.txt >/dev/null <<EOF
IT Admin Drop -- escalation-tier access only
==============================================
If you can read this, you've authenticated as svc-helpdesk-lead.

Drop flag: $(flag 7)

See handoff-notes.txt for what's still open on this engagement.
EOF

sudo tee /srv/shares/it-admin-drop/handoff-notes.txt >/dev/null <<EOF
Handoff notes
==============
Still open on this engagement:
- A service account (look for SPNs on domain accounts) is running
  with a crackable password -- worth revisiting with a Kerberoasting
  pass once you're set up for it.
- svc-helpdesk-lead's own directory "description" field has something
  else worth reading, if your tools surface it.

Flag: $(flag 8)
EOF

sudo chmod -R a+rX /srv/shares

sudo tee -a /etc/samba/smb.conf >/dev/null <<EOF

[reception]
    path = /srv/shares/reception
    guest ok = yes
    browseable = yes
    read only = yes

[hr-confidential]
    path = /srv/shares/hr-confidential
    guest ok = no
    browseable = no
    read only = yes
    valid users = ${DOMAIN}\\${WEAK_USER}, ${DOMAIN}\\${ESCALATION_USER}, ${DOMAIN}\\Administrator

[it-admin-drop]
    path = /srv/shares/it-admin-drop
    guest ok = no
    browseable = no
    read only = yes
    valid users = ${DOMAIN}\\${ESCALATION_USER}, ${DOMAIN}\\Administrator
EOF

sudo smbcontrol all reload-config >/dev/null 2>&1 || true

echo "Done."
