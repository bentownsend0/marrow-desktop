# Runs on the Mac and needs Lima 2.2 or later. Everything else happens inside the virtual machine.
VM ?= marrow
APP ?= docs/research/graphics
ARGS ?= window
SHOT ?= build/desktop.png
IN := limactl shell --workdir / $(VM)
# Runs a command with a /mnt of its own. What the command mounts there is in memory and is gone when it ends.
ASIDE := $(IN) unshare --map-root-user --mount
# Sends a folder without the Mac's account names or extended attributes.
SEND := COPYFILE_DISABLE=1 tar -c --no-xattrs --uid 0 --gid 0 --uname root --gname root -C

.PHONY: vm run view shot vm-check isolation graphics pictures kernel check check-fast
.DELETE_ON_ERROR:

vm: ## Build the virtual machine, or bring it up to date
	vm/build.sh '$(VM)'

run: ## Build the program in APP and start it on the desktop with ARGS. Only for code you trust, because it runs as the person
	$(SEND) '$(APP)' . -C '$(CURDIR)/apps' marrow_ui | $(IN) marrow-run $(ARGS)

view: ## Open the desktop in Screen Sharing, with the Mac's mouse and keyboard. It stays open until Control-C
	@python3 -I vm/view.py '$(VM)'

shot: ## Save a picture of the desktop to SHOT. Nothing is saved in the virtual machine
	@vm/shot.sh '$(VM)' '$(SHOT)'

vm-check: ## Check the virtual machine, and that agent accounts are closed off. It stops all agents, so it runs only in a machine that you have set aside for tests
	vm/check.sh '$(VM)'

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

pictures: ## Compare the gallery, a glass panel and the menu bar on a headless screen with the mockup's colours, and use the menu bar. Pictures end up in /var/lib/marrow-pictures in the virtual machine
	@$(MAKE) --no-print-directory run APP=apps/gallery ARGS=light
	@$(MAKE) --no-print-directory run APP=apps/menu_bar ARGS=light
	@$(IN) on-desktop systemctl --user stop marrow-gallery marrow-menu_bar
	$(SEND) . apps/gallery/pictures.sh docs/design/mockups/index.html | $(IN) sudo systemd-run --quiet --wait --pipe --collect \
	  -p DynamicUser=yes -p StateDirectory=marrow-pictures -p WorkingDirectory=/var/lib/marrow-pictures \
	  sh -ec 'tar -x; exec bash apps/gallery/pictures.sh /opt/marrow/bin docs/design/mockups/index.html'

check: ## Run every check in the virtual machine: Blood packages, kernel tests, shell syntax and documents
	@tools/in-vm.sh '$(VM)'

check-fast: ## Run the checks that take under 10 seconds, as the Claude Code hook does
	@tools/in-vm.sh '$(VM)' --fast
