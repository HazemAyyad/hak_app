# Account and sign-in review — 28 November 2026

- The shared account page and its entry points use “My account”. Email and the Haq password are visible first by default. Google and Facebook follow in one row, with unmodified official provider logos and accessible sign-in labels. There is no email disclosure or “close email sign-in” action.
- Email registration, field validation, password visibility, recovery capability gating, session ownership and the local-data merge choice retain their behavior. The password label explicitly refers to the Haq password.
- Invalid email credentials show a specific translated message. Network and ambiguous-account errors keep their separate handling. Real email registration, logout and re-login succeeded on Redmi; a deliberately wrong password was rejected.
- The signed-in page leads with the photo, name, email and connection status. Quran saving details, additional account options and backup tools are collapsed. Saving status does not imply that every section has finished syncing.
- Backup activity storage is opened when its disclosure is expanded. Association pending requests are shown only for accounts with association access.
- All new labels have Arabic, English and Turkish translations. The existing colors and typography are retained.
- Real Google and Facebook sign-in and synchronization succeeded on the connected Redmi before this presentation update. Google profile photo upload and deletion also succeeded using the public Haq logo. The separate test accounts were not merged with the original manager account.
- Account requests explicitly accept JSON, preventing Laravel validation redirects from hiding an invalid-password message. Focused tests cover email registration/login, provider row layout, preserving the local-data choice, social dialog dismissal, account isolation, and navigation from settings. Current device acceptance evidence and the final APK manifest are in the dated F-drive QA artifacts.
