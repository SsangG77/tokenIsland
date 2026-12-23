# Token Island website

Static intro site built for AI search (ChatGPT, Claude, Perplexity) and normal search.

- Edit copy in `src/content.py` (9 languages). Facts come only from the App Store listing, the privacy policy and the app code.
- Build: `python3 website/src/build.py` (set `SITE_URL` if the domain changes) → `website/public/`.
- Output: `/<lang>/`, `/<lang>/guide/`, `/<lang>/faq/`, `/<lang>/llms.txt`, `/llms.txt`, `/robots.txt`, `/sitemap.xml`.
- JSON-LD: MobileApplication (home), HowTo (guide), FAQPage (faq). hreflang + x-default on every page.
- Hosting: Vercel, root directory `website/public` (`vercel.json` there sets clean URLs and text/plain for llms.txt).
