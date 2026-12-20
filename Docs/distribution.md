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

1. Bump `CURRENT_PROJECT_VERSION` on the **Bananas** target (and marketing version if you want), then archive. The build number is baked in at archive time.
2. Archive → Developer ID → notarize → staple → zip as `Bananas.zip`.
3. Put the zip at `~/Desktop/dev/bananas-releases/Bananas.zip` and run:

```sh
Scripts/ship-bananas.sh
```

That signs `appcast.xml`, uploads both files to the `v<version>` GitHub Release, and updates the download page at `gibbyfresh/public/bananas/index.html` (version + minimum macOS) and pushes it.

Sparkle compares `CURRENT_PROJECT_VERSION`, not the `0.1.0` marketing version. A recompile stays on the same release tag until the marketing version changes.

Friend install link (never changes):  
`https://github.com/tomgibb/bananas-releases/releases/latest/download/Bananas.zip`

## Banana Blaster 3D model pack

Banana Blaster's `.usdz` models live in `Packages/BananaBlaster/ModelPack/` and are **not** bundled inside `Bananas.app`. The first time a user opens Banana Blaster, the app downloads the pack once from `tomgibb/bananas-releases` and caches it in `~/Library/Application Support/Bananas/BananaBlaster/Models/`.

When you add or change models in `Packages/BananaBlaster/ModelPack/`:

1. Bump `ModelAssetStore.packVersion` in `Packages/BananaBlaster/Sources/BananaBlaster/Scene/ModelAssetStore.swift` (e.g. `v1` → `v2`) if existing players need to re-download.
2. Package and upload the pack:

```sh
Scripts/ship-blaster-models.sh
```

This publishes to the versioned tag `bananablaster-models-<version>` with `--latest=false` so `releases/latest` always remains pointed at `Bananas.zip` + `appcast.xml` for Sparkle.

For local model iteration without uploading, set `BANANABLASTER_MODELS_DIR=/path/to/Packages/BananaBlaster/ModelPack` in your Xcode scheme environment variables.
