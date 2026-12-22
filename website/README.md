# Facet Studio – website pages for celikovic.xyz

Three finished pages for the iPhone/iPad app **Facet Studio**. Plain, self-contained HTML files (no outside
CSS, scripts, fonts or images), to be served at:

| File | Address |
|---|---|
| `facet-studio/index.html` | https://celikovic.xyz/facet-studio/ (and `/facet-studio/index.html`) |
| `facet-studio/privacy-policy.html` | https://celikovic.xyz/facet-studio/privacy-policy.html |
| `facet-studio/support.html` | https://celikovic.xyz/facet-studio/support.html |

The app and its App Store listing link to the privacy and support addresses, so they have to stay exactly like this.

## Instructions for the assistant on the server

Same as for `una-piano/`: put the folder `facet-studio/` next to `playground/` and `una-piano/` in the site's
web root, with the same owner, permissions and (if needed) web server config as those folders. Don't change
anything else. Then check:

    for p in "" privacy-policy.html support.html; do
      curl -s -o /dev/null -w "%{http_code} %{content_type}  /facet-studio/$p\n" "https://celikovic.xyz/facet-studio/$p"
    done

All three must show `200 text/html` (purge them in Cloudflare if an old 404 is cached). Report the folder and
the three status lines.
