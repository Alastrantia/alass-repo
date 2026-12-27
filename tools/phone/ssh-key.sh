#!/bin/bash
# Gives this Mac a key for the iPhone, so the root password is typed once, by its owner, and stored nowhere.
K=~/.ssh/iphone4_rsa; [ -f "$K" ] || ssh-keygen -q -t rsa -b 2048 -m PEM -N '' -C iphone4 -f "$K"
O="-p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o HostKeyAlgorithms=+ssh-rsa -o KexAlgorithms=+diffie-hellman-group14-sha1,diffie-hellman-group1-sha1 -o Ciphers=+aes128-cbc"
pgrep -f "iproxy.*2222:22" >/dev/null || (iproxy 2222:22 >/dev/null 2>&1 &); sleep 1
ssh $O -o PubkeyAuthentication=no root@127.0.0.1 'mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys && echo "Done, the key is on the phone."' < "$K.pub"
