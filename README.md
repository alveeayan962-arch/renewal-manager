# Renewal Manager (Renewals)

Personal Android app to manage digital-subscription customers: renewals, shared accounts & profiles, dues (baki), loud reminders.

- Built automatically by GitHub Actions on every push to `main` → download the APK from **Releases**.
- `keystore/` holds the signing key. **Never delete it** – without it, updates can't install over the old app (data would be lost).
- Android project files are generated in CI by `flutter create`, then patched by `tool/patch_android.py`.
