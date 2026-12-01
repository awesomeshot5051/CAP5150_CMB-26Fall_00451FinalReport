#!/bin/bash
GUEST_NAME="$1"
OPERATION="$2"
SUBOP="$3"

if [ "$OPERATION" = "started" ] && [ "$SUBOP" = "begin" ]; then
    case "$GUEST_NAME" in
        OPNSense_Firewall)
            logger -t libvirt-hook "Tagging vlan-trunk0 as trunk (100,200)"
            /usr/sbin/bridge vlan del dev vlan-trunk0 vid 1
            /usr/sbin/bridge vlan add dev vlan-trunk0 vid 100
            /usr/sbin/bridge vlan add dev vlan-trunk0 vid 200
            ;;
        bastion)
            logger -t libvirt-hook "Tagging bastion-eth0 as access port VLAN 100"
            /usr/sbin/bridge vlan del dev bastion-eth0 vid 1
            /usr/sbin/bridge vlan add dev bastion-eth0 vid 100 pvid untagged
            ;;
        target1)
            logger -t libvirt-hook "Tagging target1-eth0 as access port VLAN 100"
            /usr/sbin/bridge vlan del dev target1-eth0 vid 1
            /usr/sbin/bridge vlan add dev target1-eth0 vid 100 pvid untagged
            ;;
	"vpn-gateway")
        logger -t libvirt-hook "Tagging vpn-gateway-eth0 as access port VLAN 200"
            /usr/sbin/bridge vlan del dev vpngw-eth0 vid 1
            /usr/sbin/bridge vlan add dev vpngw-eth0 vid 200 pvid untagged
        ;;
	target2)
        logger -t libvirt-hook "Tagging target2-eth0 as access port VLAN 200"
            /usr/sbin/bridge vlan del dev target2-eth0 vid 1
            /usr/sbin/bridge vlan add dev target2-eth0 vid 200 pvid untagged
        ;;
        decoy100-a)
            logger -t libvirt-hook "Tagging decoy100a-eth0 as access port VLAN 100"
            /usr/sbin/bridge vlan del dev decoy100a-eth0 vid 1
            /usr/sbin/bridge vlan add dev decoy100a-eth0 vid 100 pvid untagged
            ;;
        decoy100-b)
            logger -t libvirt-hook "Tagging decoy100b-eth0 as access port VLAN 100"
            /usr/sbin/bridge vlan del dev decoy100b-eth0 vid 1
            /usr/sbin/bridge vlan add dev decoy100b-eth0 vid 100 pvid untagged
            ;;
        decoy200-a)
            logger -t libvirt-hook "Tagging decoy200a-eth0 as access port VLAN 200"
            /usr/sbin/bridge vlan del dev decoy200a-eth0 vid 1
            /usr/sbin/bridge vlan add dev decoy200a-eth0 vid 200 pvid untagged
            ;;
        decoy200-b)
            logger -t libvirt-hook "Tagging decoy200b-eth0 as access port VLAN 200"
            /usr/sbin/bridge vlan del dev decoy200b-eth0 vid 1
            /usr/sbin/bridge vlan add dev decoy200b-eth0 vid 200 pvid untagged
            ;;
        netmapper)
            logger -t libvirt-hook "Tagging netmapper VLAN100/VLAN200 interfaces"
            /usr/sbin/bridge vlan del dev netmap-eth0 vid 1
            /usr/sbin/bridge vlan add dev netmap-eth0 vid 100 pvid untagged
            /usr/sbin/bridge vlan del dev netmap-eth1 vid 1
            /usr/sbin/bridge vlan add dev netmap-eth1 vid 200 pvid untagged
            ;;
	esac
fi

exit 0
