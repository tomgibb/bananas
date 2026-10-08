# Distribution

Direct download for friends. Not Mac App Store.

Bundle ID: `com.redhooktech.bananas` — do not change after friends install a Sparkle build.

## Repos

- **Private code:** `https://github.com/tomgibb/banana` (source stays here)
- **Public releases only:** `https://github.com/tomgibb/bananas-releases`  
  Holds GitHub Releases with `Bananas.zip` + `appcast.xml`. No app source required.

## Stable download URLs (public repo)

- App: `https://github.com/tomgibb/bananas-releases/releases/latest/download/Bananas.zip`
- Sparkle feed: `https://github.com/tomgibb/bananas-releases/releases/latest/download/appcast.xml`

## Ship a build

1. Bump `CURRENT_PROJECT_VERSION` (and marketing version if you want).
2. Archive → Developer ID → notarize → staple → zip as `Bananas.zip`.
3. Put the zip in `~/Desktop/bananas-releases/` and run:

```sh
/tmp/sparkle-tools/bin/generate_appcast \
  --download-url-prefix "https://github.com/tomgibb/bananas-releases/releases/latest/download/" \
  ~/Desktop/bananas-releases/
```

(If `/tmp/sparkle-tools` is gone, download [Sparkle 2.9.6](https://github.com/sparkle-project/Sparkle/releases/tag/2.9.6) and use its `bin/generate_appcast`. Allow Keychain access.)

4. On **bananas-releases** (not the private code repo): create a GitHub Release, attach **both** `Bananas.zip` and `appcast.xml`, publish as Latest (not draft / not pre-release).

Friend install link (never changes):  
`https://github.com/tomgibb/bananas-releases/releases/latest/download/Bananas.zip`
