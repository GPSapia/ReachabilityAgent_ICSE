if [ "$#" -eq 4 ]; then

        if [ "$3" = "kernel" ]; then
                # no snapshot mode in this case
                qemu-system-x86_64 \
                        -m 2G \
                        -smp 2 \
                        -kernel $1/arch/x86_64/boot/bzImage \
                        -append "console=ttyS0 root=/dev/sda earlyprintk=serial net.ifnames=0 nokaslr" \
                        -drive file=$2/$4.img,format=raw \
                        -net user,host=10.0.2.10,hostfwd=tcp:127.0.0.1:65334-:22,hostfwd=tcp:127.0.0.1:1234-:1234 \
                        -net nic,model=e1000 \
                        -fsdev local,id=fsdev0,path=/LinuxKernel/linux-stable,security_model=mapped \
                        -device virtio-9p-pci,fsdev=fsdev0,mount_tag=kernelMount \
                        -enable-kvm \
                        -nographic \
                        -pidfile vm.pid \
                        2>&1 | tee vm.log
        elif [ "$3" = "user" ]; then
                qemu-system-x86_64 \
                        -m 2G \
                        -smp 2 \
                        -kernel $1/arch/x86_64/boot/bzImage \
                        -append "console=ttyS0 root=/dev/sda earlyprintk=serial net.ifnames=0 nokaslr" \
                        -drive file=$2/$4.img,format=raw \
                        -net user,host=10.0.2.10,hostfwd=tcp:127.0.0.1:65334-:22,hostfwd=tcp:127.0.0.1:1234-:1234 \
                        -net nic,model=e1000 \
                        -fsdev local,id=fsdev0,path=/LinuxKernel/linux-stable,security_model=mapped \
                        -device virtio-9p-pci,fsdev=fsdev0,mount_tag=kernelMount \
                        -enable-kvm \
                        -nographic \
                        -pidfile vm.pid \
                        -snapshot \
                        2>&1 | tee vm.log
        else
                echo "Invalid execution mode: either 'kernel' or 'user'"
        fi
else
        echo "Usage: ./runQemu.sh <kernelPath> <imagePath> <runMode> <imageName>"
fi