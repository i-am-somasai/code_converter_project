#!/bin/bash
set -e

echo "=========================================="
echo " Installing Docker and prerequisites "
echo "=========================================="

sudo apt-get update
sudo apt-get install -y ca-certificates curl gnupg python3-venv python3-pip make git

sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc

echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

sudo apt-get update
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

echo "=========================================="
echo " Adding user to docker group "
echo "=========================================="
sudo usermod -aG docker $USER

echo "=========================================="
echo " Cloning OpenLane "
echo "=========================================="
cd $HOME
if [ ! -d "OpenLane" ]; then
    git clone https://github.com/The-OpenROAD-Project/OpenLane.git
fi
cd OpenLane
make

echo "=========================================="
echo " Installation Complete! "
echo "=========================================="
echo "Please completely log out and log back in, or run 'newgrp docker' to apply the docker group changes before using OpenLane."
