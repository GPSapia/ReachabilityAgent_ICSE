# Parse arguments
while [[ $# -gt 0 ]]; do
    case "$1" in
        --kernelPath)
            if [[ -n "$2" && ! "$2" =~ ^-- ]]; then
                KERNEL_PATH="$2"
                shift 2
            else
                echo "Error: --kernelPath requires local path to kernel code"
                return 1
            fi
            ;;
        --qemuImage)
           QEMU_IMAGE="$2"
           shift 2
           ;;
        *)
            echo "Unknown argument: $1"
            return 1
            ;;
    esac
done

# Check if the executable path was provided
if [[ -z "$KERNEL_PATH" ]]; then
    echo "Error: --kernelPath argument is required"
    return 1
fi

# Check if the executable exists and is executable
if [[ ! -d "$KERNEL_PATH" ]]; then
    echo "Error: '$KERNEL_PATH' does not exist"
    return 1
fi

# Check if the executable path was provided
if [[ -z "$QEMU_IMAGE" ]]; then
    echo "Error: --qemuImage argument is required"
    return 1
fi

[ -d "$KERNEL_PATH/${QEMU_IMAGE}image" ] && rm -rf "$KERNEL_PATH/${QEMU_IMAGE}image"         # trixieImage or bookwormImage
mkdir -p "$KERNEL_PATH/${QEMU_IMAGE}image"

cp QEMU_utils/create-image.sh $KERNEL_PATH/${QEMU_IMAGE}image/
cp QEMU_utils/setupMachine.sh $KERNEL_PATH/${QEMU_IMAGE}image/
cp QEMU_utils/runQemu.sh $KERNEL_PATH

python3 -m venv agentVenv
source agentVenv/bin/activate

pip3 install -r SWE-agent/requirements.txt

mkdir -p launchers/repoMock
cd launchers/repoMock && git init && echo "test" > test && git add . && git commit -m "test" 
cd ../..
mkdir -p launchers/problemStatementsMock

clang++ -c -o coverageCollectionVirtualBox/cmp_callback.o coverageCollectionVirtualBox/cmp_callback.cpp -O2 -fPIC
ar cr coverageCollectionVirtualBox/libcmp_callback.a coverageCollectionVirtualBox/cmp_callback.o

agentPath=`pwd`
cd $KERNEL_PATH
cd ${QEMU_IMAGE}image
chmod +x create-image.sh
./create-image.sh -d $QEMU_IMAGE --agent-path $agentPath
# Kernel setup: the assumption here is that the kernel was compiled with the required flags (static analysis is run manually)
cd $KERNEL_PATH
mkdir -p linux_modules_forQEMU
INSTALL_MOD_PATH=./linux_modules_forQEMU make modules_install
rm linux_modules_forQEMU/lib/modules/6.13.0-rc7-ga62740e4fd03-dirty/build       # To avoid copying the whole kernel on the QEMU machine
cd ${QEMU_IMAGE}image
# Temporary: I use bookworm
qemu-img resize $QEMU_IMAGE.img +20G

# After the above, just run QEMU (WITHOUT SNAPSHOT MODE) and
#   1) On QEMU (this happens in the `setupMachine.sh kernel` script)
#
#       parted /dev/sda resizepart 1 100%
#       resize2fs /dev/sda
#
#   2) On the host
#
#       scp -i image/trixie.id_rsa -o StrictHostKeyChecking=no -P 65334 -r linux_modules_forQEMU/lib/modules/ root@127.0.0.1:/lib/
#
#   3) On QEMU
#
#       depmod -a
#       reboot
#
#
ssh-keygen -f '/root/.ssh/known_hosts' -R '[127.0.0.1]:65334'

cp $KERNEL_PATH/${QEMU_IMAGE}image/$QEMU_IMAGE.id_rsa $agentPath/SWE-agent/utilsToCopyOnContainer/     # Maybe to delete
cd $agentPath/SWE-agent/

docker build -t kernel_container -f docker/QEMU_LinuxKernelAgent.Dockerfile .