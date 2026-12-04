#!/usr/bin/env bash
# Prépare un VPS Ubuntu/Debian neuf, à lancer UNE fois en root :
#   curl -fsSL https://raw.githubusercontent.com/gdaume24/infra/main/scripts/bootstrap.sh | bash
# ou, si le repo est privé : scp scripts/bootstrap.sh root@IP:  puis  ssh root@IP bash bootstrap.sh
# Idempotent : on peut le relancer sans risque.
set -euo pipefail
DEPLOY_USER="${DEPLOY_USER:-deploy}"
STACK_DIR="${STACK_DIR:-/opt/stack}"
EXTRA_PORTS="${EXTRA_PORTS:-}"   # ex. EXTRA_PORTS="22000/tcp 22000/udp" pour garder Syncthing

[ "$(id -u)" -eq 0 ] || { echo "À lancer en root"; exit 1; }
log() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }

log "Mises à jour et paquets de base"
export DEBIAN_FRONTEND=noninteractive
apt-get update -q && apt-get upgrade -yq
apt-get install -yq curl git rsync ufw fail2ban unattended-upgrades
dpkg-reconfigure -fnoninteractive unattended-upgrades

log "Docker"
command -v docker >/dev/null || curl -fsSL https://get.docker.com | sh
systemctl enable --now docker

log "Utilisateur $DEPLOY_USER (sans mot de passe, accès par clé SSH uniquement)"
id "$DEPLOY_USER" >/dev/null 2>&1 || adduser --disabled-password --gecos "" "$DEPLOY_USER"
usermod -aG docker "$DEPLOY_USER"
install -d -m 700 -o "$DEPLOY_USER" -g "$DEPLOY_USER" "/home/$DEPLOY_USER/.ssh"
if [ -s /root/.ssh/authorized_keys ]; then
  cat /root/.ssh/authorized_keys >> "/home/$DEPLOY_USER/.ssh/authorized_keys"
  sort -u -o "/home/$DEPLOY_USER/.ssh/authorized_keys" "/home/$DEPLOY_USER/.ssh/authorized_keys"
  chown "$DEPLOY_USER:$DEPLOY_USER" "/home/$DEPLOY_USER/.ssh/authorized_keys"
  chmod 600 "/home/$DEPLOY_USER/.ssh/authorized_keys"
fi

log "Swap de 2 Go (évite les crashs mémoire sur un petit VPS)"
if ! swapon --show | grep -q .; then
  fallocate -l 2G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile
  grep -q '/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

log "Pare-feu : SSH, HTTP, HTTPS uniquement"
ufw allow OpenSSH && ufw allow 80/tcp && ufw allow 443/tcp && ufw allow 443/udp
for p in $EXTRA_PORTS; do ufw allow "$p"; done
ufw --force enable
# ⚠ Docker contourne ufw pour les ports publiés (`ports:`) : ne publier que 80/443 (Caddy).
if docker ps --format '{{.Names}} {{.Ports}}' | grep -E '0\.0\.0\.0:|\[::\]:' | grep -vE ':(80|443)->'; then
  echo "⚠ Les conteneurs ci-dessus exposent des ports publics que ufw ne bloque PAS."
fi

log "Durcissement SSH"
if [ -s "/home/$DEPLOY_USER/.ssh/authorized_keys" ]; then
  cat > /etc/ssh/sshd_config.d/99-hardening.conf <<CONF
PasswordAuthentication no
PermitRootLogin prohibit-password
CONF
  systemctl reload ssh 2>/dev/null || systemctl reload sshd
else
  echo "⚠ Aucune clé SSH trouvée : connexion par mot de passe laissée active. Ajoute ta clé puis relance."
fi
systemctl enable --now fail2ban

install -d -o "$DEPLOY_USER" -g "$DEPLOY_USER" "$STACK_DIR"
log "Terminé. Prochaine étape : créer $STACK_DIR/.env et $STACK_DIR/apps/*/.env (voir README)."
