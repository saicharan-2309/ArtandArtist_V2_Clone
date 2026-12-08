# Website launch checklist (target: live before 1 January 2027)

✅ done and checked · 👤 needs the owner (an account, a decision or a person) · ➖ decided against, with the reason

## 1. Review and safe releases
- ✅ Automatic checks on GitHub for every change: `mobile-ci.yml` (format, analysis, tests, Android and iPhone builds) and `web-ci.yml` (website function tests, web build).
- ✅ Safe release (`scripts/release-web.sh`): code checks → build → the exact build tested locally like the live site → publish → live checks → automatic rollback on failure. One-command rollback: `bash scripts/deploy-web.sh rollback`. See [RELEASE.md](RELEASE.md).
- ✅ Work happens on a branch (`web-launch`) and reaches `main` when finished.
- 👤 **Branch protection**: GitHub → Settings → Branches → add a rule for `main`: require a pull request and require the "Mobile CI" and "Web CI" checks to pass. (Private repositories need a paid GitHub plan for this.)
- ➖ Separate staging website: Vercel's previews sit behind a Vercel login, and letting scripts past it was refused as unsafe. Instead the exact release build is tested locally with the live site's routing, functions and security rules before it goes up, and the live site is tested again straight after.
- ➖ Gradual rollout to a share of visitors: not worth it at this size; instant rollback covers the risk.

## 2. Design
- ✅ Professional-network layout (top bar, three columns), light and dark, checked at 1024–1440 px; under 1000 px the phone layout is used.
- 👤 Designer sign-off (Figma or similar) if you want one before launch.

## 3. Found on Google and in shared links
- ✅ Public cards for profiles, houses, open roles and shared projects (name, photo, craft, city, short summary only), with title, description, preview image and structured data. Everything else stays members-only.
- ✅ "Show my profile outside Art and Artist" switch (Settings → Privacy and safety).
- ✅ `sitemap.xml`, `robots.txt`, a 1200×630 share image.
- 👤 **Google Search Console**: add `www.artandartist.co.in` (verify with a DNS record in Vercel), then submit `https://www.artandartist.co.in/sitemap.xml`.

## 4. Speed
- ✅ A readable card (on shared links) or the logo shows at once while the app loads.
- ✅ 1.3 MB of unused icon fonts no longer downloaded.
- ✅ Measured with `qa/web/speed.mjs` (slow phone and broadband); repeat visits load from cache in about 2 s.

## 5. Browsers
- ✅ Edge, Firefox and WebKit (Safari's engine): signed-out and signed-in screens.
- 👤 A quick look in real Safari on a Mac or iPhone.

## 6. Accessibility
- ✅ Keyboard: everything reachable with Tab, pressed with Enter or Space, with a visible focus ring; Tab reads column by column.
- ✅ Contrast to WCAG AA for text colours; every control has a name for screen readers (`qa/web/a11y.mjs`).
- 👤 A short test with a real screen reader (NVDA on Windows is free).

## 7. Watching the live site
- ✅ Crash reports reach Sentry from the website (they never did before).
- ✅ Visit counts and page speed (Vercel Analytics and Speed Insights, no cookies).
- ✅ Uptime check every 30 minutes (`web-uptime.yml`).
- 👤 Make sure GitHub Actions is enabled for the repository and that GitHub emails you about failed workflows (GitHub → Settings → Notifications → Actions).

## 8. Legal and trust
- ✅ Privacy policy 1.2: public cards, the website, Vercel; existing members are asked to agree again once.
- ✅ Security audit with repeatable attack tests: [docs/audit/2026-12-07.md](../audit/2026-12-07.md).
- 👤 Lawyer review of the privacy policy and terms (India's DPDP Act).
- 👤 Independent security test (fixed price, including a re-test).

## 9. Documentation
- ✅ [README](../../README.md), [Techstack](../../Techstack.md), [RELEASE.md](RELEASE.md), [QA.md](QA.md), this checklist, the audit report.

## Phones
- 👤 Android build 34 (house invitations, the new privacy switch) to Google Play; the iPhone build from Codemagic to the App Store.
