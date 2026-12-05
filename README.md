# infra · ma stack de déploiement auto-hébergée

Tous mes projets tournent sur un seul VPS, décrit entièrement dans ce repo :
**un `git push` suffit pour mettre la production à jour.**

```
Internet ──► Caddy (HTTPS automatique, Let's Encrypt)
               ├── mondomaine.fr              ──► portfolio
               ├── assuragent.mondomaine.fr   ──► AssurAgent (Angular + nginx)
               │                                     └── réseau privé ──► API FastAPI (RAG + agent)
               ├── sante-mentale.mondomaine.fr ──► Santé mentale (Streamlit)
               │                                     └── réseau privé ──► API FastAPI (scikit-learn)
               └── devsocial.mondomaine.fr    ──► Dev Social Network (Angular + nginx)
                                                     └── réseau privé ──► API Spring Boot ──► MySQL
```

| Brique | Rôle |
|---|---|
| **Docker Compose** | une seule commande pour toute la stack ; chaque app dans `apps/<nom>/compose.yml` (`include`) |
| **Caddy** | reverse proxy, certificats HTTPS obtenus et renouvelés seuls, en-têtes de sécurité |
| **GHCR** | les repos applicatifs construisent leurs images ; le serveur ne compile rien |
| **GitHub Actions** | valide la config (compose + Caddyfile) puis déploie par SSH |
| **bootstrap.sh** | transforme un Ubuntu neuf en serveur prêt : Docker, pare-feu, fail2ban, swap, SSH par clé uniquement |

## Principes
- **Infrastructure as code** : rien n'est configuré à la main sur le serveur, sauf les secrets.
- **Secrets hors git** : seuls les `.env.example` sont versionnés ; les `.env` réels n'existent que sur le VPS et ne sont jamais écrasés par le déploiement.
- **Isolation** : l'API n'est jamais exposée ; seul Caddy ouvre les ports 80/443.
- **Portabilité** : les images sont sur GHCR, donc la stack peut changer d'hébergeur sans rien reconstruire.

## Flux de déploiement
1. Push sur `main` d'un repo applicatif (ex. `assuragent`) → la CI publie `ghcr.io/gdaume24/assuragent-*:latest`, puis lance `scripts/deploy.sh` sur le VPS.
2. Push sur `main` de ce repo → validation, envoi des fichiers par `rsync`, puis `deploy.sh` (`docker compose pull && up -d --wait`).

## Installation (une seule fois)
1. **Clé SSH** sur le VPS pour `root` (panneau de l'hébergeur ou `ssh-copy-id root@IP`).
2. **Bootstrap** : `scp scripts/bootstrap.sh root@IP: && ssh root@IP bash bootstrap.sh` (ports en plus : `ssh root@IP "EXTRA_PORTS='22000/tcp 22000/udp' bash bootstrap.sh"`)
3. **DNS** : un enregistrement `A` pour `@` et `*` vers l'IP du VPS. Sans domaine : `DOMAIN=<ip-avec-tirets>.sslip.io`.
4. **Secrets sur le serveur** (`ssh deploy@IP`) : créer `/opt/stack/.env` et `/opt/stack/apps/assuragent/.env` à partir des `.env.example`.
5. **GitHub** (ce repo et `assuragent`) : *Settings → Secrets and variables → Actions*
   - variables `VPS_HOST` (IP) et `VPS_USER` (`deploy`)
   - secret `VPS_SSH_KEY` (clé privée dédiée au déploiement)
6. Lancer le workflow **Deploy** (onglet *Actions → Run workflow*).

## Ajouter une application
1. `apps/<nom>/compose.yml` avec ses services sur le réseau `edge`
2. `caddy/sites/<nom>.caddy` : `<nom>.{$DOMAIN} { reverse_proxy <service>:<port> }`
3. Une ligne dans `include:` de `compose.yml`, puis push.

## Commandes utiles (sur le VPS, dans `/opt/stack`)
```bash
docker compose ps                     # état des services
docker compose logs -f assuragent-api # logs en direct
./scripts/deploy.sh                   # redéploiement manuel
ASSURAGENT_TAG=<sha> docker compose up -d   # retour à une version précise
```

## Et si je quitte le VPS ?
Les mêmes images tournent ailleurs sans modification :
- **Front / portfolio** (statique) : Cloudflare Pages, Netlify ou GitHub Pages.
- **API AssurAgent** : Render, Koyeb ou Hugging Face Spaces (Docker), avec la même `LLM_API_KEY` en variable d'environnement.
- Ou n'importe quel autre serveur : `bootstrap.sh`, copier les `.env`, `deploy.sh`.
