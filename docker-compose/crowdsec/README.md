# CrowdSec Configuration

This directory contains the CrowdSec setup for the homelab project, monitoring Traefik access logs and host SSH authentication logs.

## Important Note on Blocking (Bouncers)

This Compose stack only deploys the **CrowdSec Agent**, which is responsible for log parsing, threat detection, and managing the local database.

**CrowdSec itself does not block IPs.** To actively block malicious IPs that are detected, you must install and configure a **CrowdSec Bouncer**.

Recommended bouncers for this setup:
1. **Traefik Bouncer**: A middleware plugin for Traefik that checks incoming requests against the CrowdSec database and drops malicious ones.
2. **Firewall Bouncer (iptables/nftables)**: Typically installed directly on the Docker host machine to block connections at the OS firewall level, protecting SSH and other exposed ports.

For instructions on installing bouncers, please refer to the official [CrowdSec Bouncer Hub](https://hub.crowdsec.net/author/crowdsecurity/categories/bouncers).
