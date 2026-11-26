#!/bin/bash
# S'execute DANS le conteneur. Lit /root/annexe.env (NOM, NODE_MAJEUR, ADRESSE_PUBLIQUE, PORT_SSH, CLIENT).
set -eu
. /root/annexe.env
export DEBIAN_FRONTEND=noninteractive
echo "== locales, fuseau"
sed -i 's/^# *fr_FR.UTF-8/fr_FR.UTF-8/' /etc/locale.gen; locale-gen >/dev/null 2>&1
echo 'LANG=fr_FR.UTF-8' > /etc/default/locale
ln -sf /usr/share/zoneinfo/Europe/Paris /etc/localtime
echo "== depots Debian"
. /etc/os-release
cat > /etc/apt/sources.list <<APT
deb http://deb.debian.org/debian $VERSION_CODENAME main
deb http://deb.debian.org/debian $VERSION_CODENAME-updates main
deb http://security.debian.org/debian-security $VERSION_CODENAME-security main
APT
apt-get update -qq && apt-get upgrade -y -qq >/dev/null
echo "== Node $NODE_MAJEUR"
curl -fsSL "https://deb.nodesource.com/setup_${NODE_MAJEUR}.x" -o /tmp/node.sh && bash /tmp/node.sh >/dev/null 2>&1 && rm -f /tmp/node.sh
apt-get install -y -qq nodejs >/dev/null
echo "== Docker"
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/debian/gpg | gpg --dearmor --yes -o /etc/apt/keyrings/docker.gpg 2>/dev/null
chmod a+r /etc/apt/keyrings/docker.gpg
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/debian $VERSION_CODENAME stable" > /etc/apt/sources.list.d/docker.list
apt-get update -qq && apt-get install -y -qq docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin >/dev/null
systemctl enable --now docker >/dev/null 2>&1
echo "== compte dev"
id dev >/dev/null 2>&1 || useradd -m -s /bin/bash -G docker,sudo -c "Annexe $CLIENT" dev
passwd -l dev >/dev/null
printf "dev ALL=(ALL) NOPASSWD:ALL\n" > /etc/sudoers.d/dev && chmod 440 /etc/sudoers.d/dev && visudo -cf /etc/sudoers.d/dev >/dev/null
install -d -m 700 -o dev -g dev /home/dev/.ssh
touch /home/dev/.ssh/authorized_keys && chown dev:dev /home/dev/.ssh/authorized_keys && chmod 600 /home/dev/.ssh/authorized_keys
echo "== Claude Code"
npm install -g @anthropic-ai/claude-code >/dev/null 2>&1
echo "== SSH"
cat > /etc/ssh/sshd_config.d/annexe.conf <<SSHD
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
AllowUsers dev
X11Forwarding no
AllowTcpForwarding yes
ClientAliveInterval 120
SSHD
ssh-keygen -A >/dev/null 2>&1; systemctl enable --now ssh >/dev/null 2>&1; systemctl restart ssh
echo "== depots"
install -d -o dev -g dev /srv/depots
cat > /usr/local/bin/nouveau-depot <<SCRIPT
#!/bin/bash
set -eu
n="\${1:-}"
case "\$n" in ""|*[^a-zA-Z0-9_-]*) echo "usage : nouveau-depot <nom> (lettres, chiffres, - _)" >&2; exit 1 ;; esac
d=/srv/depots/\$n.git
[ -e "\$d" ] && { echo "le depot \$n existe deja" >&2; exit 1; }
git init -q --bare --initial-branch=main "\$d"
echo "git clone ssh://dev@$ADRESSE_PUBLIQUE:$PORT_SSH/srv/depots/\$n.git"
SCRIPT
chmod 755 /usr/local/bin/nouveau-depot
cat > /etc/motd <<MOTD

  Annexe de developpement — $CLIENT
  Conteneur isole : le serveur qui l'heberge, ses donnees et ses applications
  en production vous sont inaccessibles. Ici vous avez sudo et Docker.

    claude                  l'assistant (/login avec votre compte Claude)
    nouveau-depot <nom>     creer un depot git
    df -h /                 place restante

MOTD
echo "== versions"
echo "  $(node --version) | $(docker --version | cut -d, -f1) | $(claude --version 2>&1 | head -1)"
