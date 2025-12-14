#!/bin/bash
set -e

### Coinlinx Installer ###
### WARNING: THIS WILL WIPE A DISK COMPLETELY ###

clear
echo "=== Coinlinx Installer ==="
echo

# --- checks ---
if [[ $EUID -ne 0 ]]; then
  echo "Run as root"
  exit 1
fi

if ! command -v pacstrap >/dev/null; then
  echo "This must be run from an Arch-based live environment"
  exit 1
fi

# --- select disk ---
lsblk
echo
read -rp "Enter target disk (example: /dev/sda): " DISK

if [[ ! -b "$DISK" ]]; then
  echo "Invalid disk"
  exit 1
fi

echo
read -rp "ALL DATA ON $DISK WILL BE LOST. Continue? (yes/no): " CONFIRM
[[ "$CONFIRM" != "yes" ]] && exit 0

# --- partition disk (UEFI) ---
wipefs -af "$DISK"
parted -s "$DISK" mklabel gpt
parted -s "$DISK" mkpart ESP fat32 1MiB 513MiB
parted -s "$DISK" set 1 esp on
parted -s "$DISK" mkpart ROOT ext4 513MiB 100%

EFI_PART="${DISK}1"
ROOT_PART="${DISK}2"

mkfs.fat -F32 "$EFI_PART"
mkfs.ext4 -F "$ROOT_PART"

mount "$ROOT_PART" /mnt
mkdir -p /mnt/boot
mount "$EFI_PART" /mnt/boot

# --- install base system ---
pacstrap /mnt \
  base \
  linux \
  linux-firmware \
  networkmanager \
  sudo \
  bash \
  coreutils \
  util-linux \
  filesystem \
  grub \
  efibootmgr \
  nano

genfstab -U /mnt >> /mnt/etc/fstab

# --- chroot config ---
arch-chroot /mnt /bin/bash <<EOF

set -e

ln -sf /usr/share/zoneinfo/UTC /etc/localtime
hwclock --systohc

echo "en_US.UTF-8 UTF-8" > /etc/locale.gen
locale-gen
echo "LANG=en_US.UTF-8" > /etc/locale.conf

echo "coinlinx" > /etc/hostname

cat > /etc/hosts <<HOSTS
127.0.0.1   localhost
::1         localhost
127.0.1.1   coinlinx.localdomain coinlinx
HOSTS

systemctl enable NetworkManager

echo "Set root password"
passwd

useradd -m -G wheel -s /bin/bash coinlinx
echo "Set password for user 'coinlinx'"
passwd coinlinx

sed -i 's/^# %wheel ALL=(ALL:ALL) ALL/%wheel ALL=(ALL:ALL) ALL/' /etc/sudoers

grub-install --target=x86_64-efi --efi-directory=/boot --bootloader-id=Coinlinx
grub-mkconfig -o /boot/grub/grub.cfg

EOF

# --- finish ---
umount -R /mnt

echo
echo "=== Installation Complete ==="
echo "You can reboot now."
