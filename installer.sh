#!/bin/bash

echo "=============================================="
echo "  Welcome to installer MikroTik Famaserver.com "
echo "=============================================="
echo ""

# Detect Linux distribution
detect_distribution() {
    if [ -f /etc/os-release ]; then
        source /etc/os-release
        case "$ID" in
            ubuntu|debian) PM="apt-get" ;;
            centos) PM="yum" ;;
            fedora) PM="dnf" ;;
            *) echo "Unsupported distribution!"; exit 1 ;;
        esac
    else
        echo "Unsupported distribution!"; exit 1
    fi
}

# Install dependencies
check_dependencies() {
    detect_distribution
    local deps=(wget curl p7zip-full coreutils unzip)
    for dep in "${deps[@]}"; do
        if ! command -v "$dep" &> /dev/null; then
            echo "$dep missing. Installing..."
            sudo $PM update -y
            sudo $PM install "$dep" -y
        fi
    done
}

# Detect root disk
detect_root_disk() {
    ROOT_PARTITION=$(mount | grep 'on / type' | awk '{print $1}' | sed 's/[0-9]*$//')
    if [[ -z "$ROOT_PARTITION" ]]; then
        echo "Cannot detect root disk. Exiting."; exit 1
    fi
    echo "Detected root disk: $ROOT_PARTITION"
}

# Install MikroTik CHR v6
install_chr_image() {
    check_dependencies
    detect_root_disk
    echo "Downloading RouterOS v6 CHR..."
    wget https://download.mikrotik.com/routeros/6.49.9/chr-6.49.9.img.zip -O chr6.img.zip
    unzip chr6.img.zip -d chr6.img
    echo "!! ALL DATA ON THIS DISK WILL BE LOST !!"
    read -p "Are you sure? Type YES to continue: " confirm
    if [[ "$confirm" != "YES" ]]; then
        echo "Aborted."; exit 0
    fi
    echo "Flashing CHR to $ROOT_PARTITION ..."
    dd if=chr6.img/chr-6.49.9.img bs=4M of="$ROOT_PARTITION" status=progress
    sync
    echo "Installed CHR v6, rebooting in 5 seconds..."
    sleep 5
    reboot
}

# Install Docker if missing
check_and_install_docker() {
    check_dependencies
    if ! command -v docker &> /dev/null; then
        echo "Installing Docker..."
        curl -fsSL https://get.docker.com -o get-docker.sh
        sudo sh get-docker.sh
        sudo systemctl enable docker
        sudo systemctl start docker
    fi
}

# Install MikroTik v6 Docker
install_mikrotik_docker() {
    check_and_install_docker
    IMAGE_FILE="Docker-image-Mikrotik-6.49-L6.7z"
    CONTAINER_NAME="mikrotik6_docker"

    if [ ! -f "$IMAGE_FILE" ]; then
        echo "Downloading MikroTik v6 Docker image..."
        wget https://github.com/Ptechgithub/MIKROTIK/releases/download/L6/$IMAGE_FILE
    fi

    echo "Extracting image..."
    7z e "$IMAGE_FILE"

    echo "Loading Docker image..."
    docker load --input mikrotik6_docker_livekadeh.com

    # Ask for additional ports
    read -p "Add additional ports? (y/n): " add_ports
    port_map=""
    if [[ "$add_ports" == "y" ]]; then
        read -p "Start port: " start_port
        read -p "End port: " end_port
        for ((p=start_port; p<=end_port; p++)); do
            [[ "$p" == "80" || "$p" == "8291" ]] && continue
            port_map+="-p $p:$p "
        done
    fi

    echo "Running Docker container..."
    docker run --restart unless-stopped --cap-add=NET_ADMIN --device=/dev/net/tun -d \
        --name "$CONTAINER_NAME" -p 8291:8291 -p 80:80 $port_map -ti livekadeh_com_mikrotik6_6

    read -p "Attach container now? (y/n): " attach
    if [[ "$attach" == "y" ]]; then
        docker attach "$CONTAINER_NAME"
    fi
}

# Uninstall Docker
uninstall_mikrotik_docker() {
    CONTAINER_NAME="mikrotik6_docker"
    if docker ps -a --format "{{.Names}}" | grep -q "$CONTAINER_NAME"; then
        docker stop "$CONTAINER_NAME"
        docker rm "$CONTAINER_NAME"
    fi
    if docker images -a | grep -q "livekadeh_com_mikrotik6_6"; then
        docker rmi livekadeh_com_mikrotik6_6
    fi
    echo "Removed MikroTik Docker container and image."
}

# Menu
menu() {
    clear
    echo "=============================================="
    echo "  Welcome to installer MikroTik Famaserver.com "
    echo "=============================================="
    echo "1) Install CHR v6 to disk"
    echo "2) Install MikroTik v6 via Docker"
    echo "3) Uninstall MikroTik Docker"
    echo "0) Exit"
    read -p "Choice: " choice
    case $choice in
        1) install_chr_image ;;
        2) install_mikrotik_docker ;;
        3) uninstall_mikrotik_docker ;;
        0) exit ;;
        *) echo "Invalid option." ;;
    esac
}

menu
