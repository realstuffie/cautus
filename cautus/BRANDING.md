# Cautus branding checklist

"Cautus" is a working name. It has not been cleared for use.

## Before any public use

- [ ] Search IPONZ and the trademark registers of target markets (software, SaaS, security services)
- [ ] Have the existing "Cautus" trademark management software (cautus.co.uk) assessed
- [ ] Check domains, GitHub organisation and package names
- [ ] Say the name aloud to test users ("caught us", "cautious")
- [ ] Read Wazuh's trademark policy: https://wazuh.com/legal-resources/trademark-policy/

## Always

- [ ] Keep copyright and license notices (see `LICENSE`)
- [ ] Describe the product as "Cautus, based on Wazuh", without implying endorsement
- [ ] Mark modified files and publish source as the licenses require

## Rename (user-facing)

- [ ] README and documentation
- [ ] Package descriptions, maintainer and homepage: `packages/debs/SPECS/*/debian/control`, `packages/rpms/SPECS/*.spec`
- [ ] API title: `api/api/spec/spec.yaml`
- [ ] Installers for other platforms: `packages/windows`, `packages/macos`
- [ ] Dashboard name and logos (separate dashboard repositories)
- [ ] Support, security contact and issue links, including `SECURITY.md`

## Keep unchanged for now

Renaming these risks upgrades and compatibility, and adds merge conflicts.

- Install paths such as `/var/ossec`
- Binary, service and package names
- API routes, configuration keys and index names

## Decide before release

- [ ] Package names and upgrade path, so upstream packages do not overwrite fork builds
- [ ] Feed source and its terms of use: `src/config/global-config.h` points to `cti.wazuh.com`
- [ ] CVE links in alerts: `src/wazuh_modules/vulnerability_scanner/src/scanOrchestrator/fieldAlertHelper.hpp`
