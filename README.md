 ## Setup

The prerequisites are the following:

* Download Linux Kernel 6.13.0-rc7
* QEMU 8.2.2
* Docker 27.5.1

---

To build the kernel:

```sh
# ============ BUILD THE KERNEL ============
make defconfig
make kvm_guest.config		# Needed for QEMU (make kvmconfig on older kernels)
# Set the following in .config
# CONFIG_DEBUG_INFO=y
# CONFIG_DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT=y
# CONFIG_KGDB=y
# CONFIG_RANDOMIZE_BASE=n
# CONFIG_GDB_SCRIPTS=y
# CONFIG_KGDB_SERIAL_CONSOLE=y
# CONFIG_KCOV=y
# CONFIG_KCOV_ENABLE_COMPARISONS=y
# KCOV_INSTRUMENT_ALL=y		# this sounds useful
# CONFIG_BTRFS_FS=m					 # kernel target
#
#	CONFIG_CONFIGFS_FS=y			# for QEMU to work
#	CONFIG_SECURITYFS=y

make LLVM=1 -j$(nproc)

# At this point, the following file should have been generated
ls arch/x86_64/boot/bzImage
```

To setup the agent:

```
PapaReach $> source setup.sh --kernelPath /path/to/linux/kernel --qemuImage [bookworm/trixie]
```

Choose "trixie" if you want to run the agent, "bookworm" if you want to run an invivo fuzzing campaign (LLVM compatibility reasons).

## Running the agent

To run the agent, you first need to boot the QEMU machine and run some initial setup.

For userspace targets (i.e. nginx, janus, dnsmasq, proftpd, mosquitto, lighttpd):

```sh
/path/to/linux/kernel $> ./runQemu.sh . [bookworm/trixie]image/ user [bookworm/trixie]

# Simply type "root" in the "syzkaller login:" prompt
# Once on the QEMU machine:

root@syzkaller:/opt $> ./setupMachine.sh <targetName> invivo_targets
```

where \<targetName\> can be one of:

* nginx
* janus
* proftpd
* dnsmasq
* mosquitto
* lighttpd
* kernel

Once the setup is done, you're almost ready to test the target you chose. At this point, you can insert your OpenAI key in the file **PapaReach/SWE-agent/keys.cfg**.

Now:

* If you want to launch a test on any userspace target in coverage mode, you can run:

  ```sh
  PapaReach/launchers $> ./runAgent.sh <targetFunctionID> coverage <targetName> <pathToTargetCodebase>
  ```

  for example:

  ```sh
  PapaReach/launchers $> ./runAgent.sh <targetFunctionID> coverage dnsmasq /opt/dnsmasq/dnsmasq/
  ```

  Notice that `targetFunctionID` must be a number between 1 and 5. This allows to select what's the function the agent needs to dynamically trigger.

* If instead you want to run a test in gdb mode on any userspace target, you can run:

  ```
  PapaReach/launchers $> ./runAgent.sh <targetFunctionID> gdb <targetName> <pathToTargetCodebase>
  ```

  before doing that, however, make sure you run the following on the QEMU machine:

  ```sh
  gdbserver 0.0.0.0:1234 --attach [pid of target process]
  ```

  where the argument to "--attach" is the pid of the process the agent wants to debug (for **nginx**, this is the **<u>worker process</u>**!). At this point the agent is supposed to have already started the target: if not, the agent will receive an error message when launching the `debug_start` command.
  
  **NOTE**: whenever the agent wants to restart a debugging session (e.g. because it restarts the target program with a new configuration) you have to make sure `gdbserver` is closed and relaunched with the correct pid. To give us the time to do so, the agent will restart the program with the command `restartTargetProgram`: this will just wait for user input. Restarting the program will be done manually by the user, as well as startind `gdbserver` accordingly (this could obviously be automated, but for simplicity it is currently handled this way): once done, you can press "Enter" in the agent shell.

To run the agent against the **<u>kernel target</u>**, there are some other preliminary steps to do:

* Once the QEMU machine is running, launch the following commands (some from inside the QEMU machine, some from the root of the kernel source):

  ```sh
  # From inside the QEMU machine
  parted /dev/sda resizepart 1 100%
  
  resize2fs /dev/sda
  
  # From your host, root of the kernel source
  INSTALL_MOD_PATH=./linux_modules_forQEMU make modules_install
  
  rm linux_modules_forQEMU/lib/modules/6.13.0-rc7-ga62740e4fd03-dirty/build
  
  scp -i image/trixie.id_rsa -o StrictHostKeyChecking=no -P 65334 -r linux_modules_forQEMU/lib/modules/ root@127.0.0.1:/lib/
  
  # Finally, in QEMU, load the driver
  modprobe btrfs
  lsmod		# verify the driver has been loaded
  ```
  

## While the agent is running

**IMPORTANT**: the agent always sees the code at `/opt/targetName/targetName`, so adjust the path to the source file accordingly. In particular:

* dnsmasq: `/opt/dnsmasq/dnsmasq`
* janus: `/opt/Janus/janus-gateway`
* proftpd: `/opt/nginx/nginx-1.26.2`
* nginx: `/opt/nginx/nginx-1.26.2`

Moreoever, the agent sees the kernel at:

* `/LinuxKernel/linux-stable`

## Running a fuzzing campaign

To run an invivo fuzzing campaign, the steps are the following:

  * Run the target program (e.g. nginx) under afllive
  * Replay the agent trajectory (i.e. execute the commands it launched)

All of the above must be done in a bookworm QEMU machine.

First, you have to run the following:

```sh
/opt# ./setupMachine.sh [target] invivo
```

Where `target` is the name of the software to fuzz (e.g. nginx).

Then, you can launch:

```
/opt/runFuzzingCampaign.sh <target> <campaignId>
```

After the above, just execute the agent poc stored under `/tmp`: this will achieve interaction with the amplification point of the current fuzzing campaign.

## Exploring Agent Trajectories

The results of our experiments are at:

* **experimentsResults/trajectoriesToStudy**

You can view them in the nice interface implemented by the developers of SWE-agent:

```sh
SWE-agent/inspector/ $> python3 server.py --directory ../../experimentsResults/trajectoriesToStudy/
```

open your browser at **http://localhost:8000**.

## Fuzzing Campaign Results

Fuzzing results are at `experimentResults/fuzzingResults`.
