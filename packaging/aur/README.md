# The AUR package

`hylla` on the AUR, for Arch users who are not on Omarchy. Omarchy users get
the package from `omacom/omarchy-pkgs` instead (see the recipe in the PR).

## Publishing it

```bash
git clone ssh://aur@aur.archlinux.org/hylla.git   # first time: creates it
cp packaging/aur/PKGBUILD hylla/
cd hylla
makepkg --printsrcinfo > .SRCINFO
git add PKGBUILD .SRCINFO && git commit -m "hylla 1.8.0" && git push
```

For each new release, change `pkgver`, run `updpkgsums` for the new checksum,
then `makepkg --printsrcinfo > .SRCINFO` again and push.

## Checking it before pushing

```bash
cd packaging/aur && makepkg -f          # builds and runs the tests
```
