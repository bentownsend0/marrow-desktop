# Runs on the Mac and needs Lima 2.2 or later. Everything else happens inside the virtual machine.
VM ?= marrow
APP ?= docs/research/graphics
ARGS ?= window
SHOT ?= build/desktop.png
FOR ?= 600
export FOR SEED
IN := limactl shell --workdir / $(VM)
# Runs a command with a /mnt of its own. What the command mounts there is in memory and is gone when it ends.
ASIDE := $(IN) unshare --map-root-user --mount
# Sends a folder without the Mac's account names or extended attributes.
SEND := COPYFILE_DISABLE=1 tar -c --no-xattrs --uid 0 --gid 0 --uname root --gname root -C

.PHONY: vm run desktop view shot vm-check release release-check isolation graphics pictures speed kernel check check-fast fuzz
.DELETE_ON_ERROR:

vm: ## Build the virtual machine, or bring it up to date
	vm/build.sh '$(VM)'

run: ## Build the program in APP and start it on the desktop with ARGS. Only for code you trust, because it runs as the person
	$(SEND) '$(APP)' . -C '$(CURDIR)/apps' marrow_ui -C '$(CURDIR)/pkg' folders | $(IN) marrow-run $(ARGS)

view: ## Open the desktop in Screen Sharing, with the Mac's mouse and keyboard. It stays open until Control-C
	@python3 -I vm/view.py '$(VM)'

desktop: ## Build Files, Terminal, Settings and the approval prompt, and the wallpaper, the menu bar and the Dock, and start those three. From then on they start with the desktop
	@for app in files terminal settings prompt; do $(MAKE) --no-print-directory run APP=apps/$$app ARGS=install || exit; done
	@for part in wallpaper menu_bar dock; do $(MAKE) --no-print-directory run APP=apps/$$part ARGS=session || exit; done

shot: ## Save a picture of the desktop to SHOT. Nothing is saved in the virtual machine
	@vm/shot.sh '$(VM)' '$(SHOT)'

vm-check: ## Check the virtual machine, and that agent accounts are closed off. It stops all agents, so it runs only in a machine that you have set aside for tests
	vm/check.sh '$(VM)'

release: ## Make a release from the last commit, in build/release. FROM is the web folder where it will be
	release/build.sh '$(VM)' '$(FROM)'

release-check: ## Install the release in build/release from nothing, update it and remove it again, without touching your own machines. It takes about ten minutes
	release/check.sh

fuzz: ## Send random input to the message reader and the control service for 10 minutes, or for FOR seconds, after about a minute of tests in Blood. A failure in the live part names its SEED. Only for an up-to-date machine for tests, like vm-check
	$(SEND) . vm/pins.env vm/control vm/files/control workspace.blood pkg/folders | $(ASIDE) sh -ec 'fail() { echo "FAILED: $$*" >&2; exit 1; }; \
	  [ -e /etc/marrow/only-for-tests ] || fail "this machine is not set aside for tests"; \
	  mount -t tmpfs tmpfs /mnt; cd /mnt; tar -x; cd vm; \
	  find pins.env control files/control ../workspace.blood ../pkg -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum | cmp -s - /usr/local/lib/marrow-control.sum || fail "this machine runs another version of the control service or of Blood. Run make vm first"; \
	  cd control; BLOOD_CC=clang-19 blood test . --fuzz 20s'
	$(IN) bash -c 'script=$$(cat); [ -n "$$script" ] && exec bash -c "$$script" fuzz "$$@" </dev/null' fuzz "$$FOR" "$$SEED" < vm/check-control.sh

kernel: ## Build the kernel and test it in QEMU, inside the virtual machine
	$(SEND) kernel --exclude build . | $(ASIDE) sh -ec 'mount -t tmpfs tmpfs /mnt; cd /mnt; tar -x; make -s -j4 test'

isolation: ## Run the tests of direct access and of saving from docs/research/isolation.md in the virtual machine
	$(IN) bash -s < docs/research/isolation/direct.sh
	$(IN) sudo systemd-run --quiet --wait --pipe --collect --uid=person -p PAMName=login \
	  bash -s /home/person < docs/research/isolation/swap.sh

graphics: ## Run the tests from docs/research/graphics.md in the virtual machine, or only the layout with ONLY=layout. Pictures end up in /var/lib/marrow-graphics there
	@$(MAKE) --no-print-directory run APP=docs/research/graphics ARGS=bar
	@$(IN) on-desktop systemctl --user stop marrow-probe
	$(IN) sudo systemd-run --quiet --wait --pipe --collect -p DynamicUser=yes -p StateDirectory=marrow-graphics \
	  bash -s /opt/marrow/bin/probe /var/lib/marrow-graphics $(ONLY) < docs/research/graphics/measure.sh

pictures: ## Compare the gallery, a glass panel, the menu bar and the Dock on a headless screen with the mockup's colours, and use the last two. Pictures end up in /var/lib/marrow-pictures in the virtual machine
	@$(MAKE) --no-print-directory run APP=apps/gallery ARGS=install
	@$(MAKE) --no-print-directory desktop
	$(SEND) . apps/gallery/pictures.sh docs/design/mockups/index.html | $(IN) sudo systemd-run --quiet --wait --pipe --collect \
	  -p DynamicUser=yes -p StateDirectory=marrow-pictures -p WorkingDirectory=/var/lib/marrow-pictures \
	  sh -ec 'tar -x; exec bash apps/gallery/pictures.sh /opt/marrow/bin docs/design/mockups/index.html'

speed: ## Time Files with 10,000 files on a headless screen of 1280x800. It fails when that is slower than ticket 007 allows. Pictures end up in /var/lib/private/marrow-speed in the virtual machine
	@$(MAKE) --no-print-directory run APP=apps/files ARGS=install
	$(SEND) . apps/files/measure.sh apps/files/many-files.sh | $(IN) sudo systemd-run --quiet --wait --pipe --collect \
	  -p DynamicUser=yes -p StateDirectory=marrow-speed -p WorkingDirectory=/var/lib/marrow-speed \
	  sh -ec 'tar -x; exec bash apps/files/measure.sh /opt/marrow/bin/files apps/files/many-files.sh .'

check: ## Run every check in the virtual machine: Blood packages, kernel tests, shell syntax and documents
	@tools/in-vm.sh '$(VM)'

check-fast: ## Run the checks that take under 10 seconds, as the Claude Code hook does
	@tools/in-vm.sh '$(VM)' --fast
