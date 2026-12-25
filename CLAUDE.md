# Gate Blaster

- Work on `main`; no feature branches or PRs.
- Ship with `./tool/release.sh`, never a bare `git push`: it builds and signs the APK on the owner's laptop before pushing, then publishes it to Releases.
- Do not add a GitHub workflow that builds APKs or publishes releases. GitHub does not have the signing key, so its APKs cannot update the installed app.
- Never commit the signing key or its password.
