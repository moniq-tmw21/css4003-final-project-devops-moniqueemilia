#!/bin/bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
echo 'net.ipv4.ip_forward=1' >/etc/sysctl.d/99-rehearsal-nat.conf
sysctl --system
apt-get update
apt-get install -y iptables-persistent nginx
WAN=$(ip route show default | awk '{print $5;exit}')
iptables -t nat -A POSTROUTING -s 10.160.10.0/24 -o "$WAN" -j MASQUERADE
iptables -A FORWARD -s 10.160.10.0/24 -j ACCEPT
iptables -A FORWARD -d 10.160.10.0/24 -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
netfilter-persistent save
cat >/etc/nginx/sites-available/default <<'NGINX'
server {
    listen 80 default_server;
    client_max_body_size 11m;
    location / {
        proxy_pass http://10.160.10.10:80;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    }
}
NGINX
nginx -t
systemctl enable --now nginx
systemctl restart nginx
