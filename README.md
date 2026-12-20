# pdm-arm64

An unofficial arm64 container image of [Proxmox Datacenter Manager](https://pdm.proxmox.com/) (PDM), for running it on something like a Raspberry Pi. Proxmox only publishes PDM for amd64.

This project isn't made, endorsed or supported by Proxmox. Please don't report problems with this image to them. Proxmox® is a registered trademark of Proxmox Server Solutions GmbH.

## Run it

```yaml
services:
  pdm:
    image: ghcr.io/techgardencode/pdm-arm64:1.2.1
    hostname: pdm # names its certificate: keep it short, the limit is 64 characters with the domain
    restart: unless-stopped
    ports: ["8443:8443"]
    tmpfs: [/run]
    environment:
      PDM_ROOT_PASSWORD_FILE: /run/secrets/pdm_root_password
    secrets: [pdm_root_password]
    volumes:
      - ./etc:/etc/proxmox-datacenter-manager
      - ./lib:/var/lib/proxmox-datacenter-manager
      - ./log:/var/log/proxmox-datacenter-manager

secrets:
  pdm_root_password:
    file: ./root-password
```

Open `https://<host>:8443` and log in as `root` in the `Linux PAM` realm. There is no default password: without `PDM_ROOT_PASSWORD_FILE`, nobody can log in as root. `etc` holds the keys to your Proxmox hosts, so protect it and back it up.

The container doesn't need to be privileged. PDM expects to own a whole machine, so its pages for this machine's network, disks, updates and power don't do anything useful here. Certificates from ACME aren't renewed either, so put a proxy in front if you want a trusted one.

Systems with 16K memory pages, such as the default Raspberry Pi 5 kernel, haven't been tested yet.

## What's in it

PDM is built from [Proxmox's source](https://git.proxmox.com/?p=proxmox-datacenter-manager.git), at the commits in [`upstream.env`](upstream.env), with the changes in [`patches`](patches):

- a fix by Luke Yasuda, which is [waiting on Proxmox's mailing list](https://lore.proxmox.com/pve-devel/20261021125228.210884-1-jing@jing.rocks/) and makes PDM compile on arm64;
- our own change: the "No valid subscriptions" reminder after each login gets a "Don't remind me again in this browser" checkbox. The dashboard still shows every host's subscription status. Proxmox funds PDM through subscriptions; if PDM is useful to you, consider one.

 Everything else is installed from Debian's and Proxmox's own package repositories.

## Staying up to date

A workflow checks Proxmox's signed package list every day. When there is a new PDM release, it builds it, runs Proxmox's tests, starts the image, logs in, and only then publishes it. The image is also rebuilt every month for Debian's security fixes, so a version tag can point to a newer build: pin the digest if you need an exact one.

If a build fails, an issue opens here and stays open until it works again.

## License

[AGPL-3.0](LICENSE), like PDM itself.
