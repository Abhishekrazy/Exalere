"""Generates lib/services/scrapers/vega_web_providers.g.dart.

Reads the bundled Vega provider manifest/URLs/triage data and creates a
const catalog of web-player fallback add-ons for every Vega provider that does
not have a native Exalere scraper engine yet.
"""
import json
import os
import re
import subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VEGA = os.path.join(ROOT, ".tmp_vega", "vega-providers-main")
OUT = os.path.join(ROOT, "lib", "services", "scrapers", "vega_web_providers.g.dart")

# Manifest `value` -> native Exalere provider id (already implemented engines).
NATIVE = {
    "vega": "vegamovies",
    "autoEmbed": "autoembed",
    "drive": "moviesdrive",
    "multi": "multimovies",
    "4khdhub": "fourkhdhub",
    "mod": "moviesmod",
    "uhd": "uhdmovies",
    "movieBox": "moviebox",
    "gokuHD": "gokuhd",
    "movies4u": "movies4u",
    "zeefliz": "zeefliz",
    "hdhub4u": "hdhub4u",
    "luxMovies": "rogmovies",
    "kissKh": "kisskh",
    "kickAssAnime": "kickassanime",
    "uniquestream": "animestream",
    "torrentio": "torrentio",
    "anikoto": "anikoto",
    "animesalt": "animesalt",
    "animeworld": "animeworld",
    "castle": "castle",
    "internetArchive": "internetarchive",
    "extraflix": "extraflix",
    "animesub": "animesub",
}

# Domains recovered from upstream provider source when urls.json/triage have
# no value. Obsolete ones are kept because the embedded browser can still
# resolve redirects/new mirrors better than a hardcoded scrape.
FALLBACK_URLS = {
    "ringz": "https://privatereporz.pages.dev",
    "netflixMirror": "https://net52.cc",
    "primeMirror": "https://net52.cc",
    "disneyMirror": "https://net52.cc",
    "ogomovies": "https://ogomovies.mobi",
    "a111477": "https://a.111477.xyz",
    "vadapav": "https://vadapav.mov",
    "flixhq": "https://flixhq.to",
    "hiAnime": "https://hianime.to",
    "animetsu": "https://animetsu.net",
    "dooflix": "https://dooflix.com",
    "guardahd": "https://guardahd.stream",
    "skyMovieHD": "https://skymovieshd.xyz",
    "everything": "https://downloadeverythingfromeverywhere.com",
    "youtube": "https://www.youtube.com",
    "kartoons": "https://kartoons.to",
    "1flex": "https://www.1flex.org",
}


def dart_str(value: str) -> str:
    return "'" + value.replace("\\", "\\\\").replace("'", "\\'").replace("$", "\\$").replace("\n", " ") + "'"


def main() -> None:
    manifest = json.load(open(os.path.join(VEGA, "manifest.json"), encoding="utf-8"))
    urls = json.load(open(os.path.join(VEGA, "urls.json"), encoding="utf-8"))
    triage = {x["id"]: x for x in json.load(open(os.path.join(ROOT, "docs", "vega-triage.json"), encoding="utf-8"))}

    rows = []
    for entry in manifest:
        value = entry["value"]
        if value in NATIVE:
            continue
        tri = triage.get(value, {})
        site = (tri.get("domain") or urls.get(value, {}).get("url") or FALLBACK_URLS.get(value, "")).strip()
        if site and not site.startswith("http"):
            site = "https://" + site
        pid = re.sub(r"[^a-z0-9]", "", value.lower())
        if not pid:
            continue
        kind = tri.get("kind") or "unknown"
        name = entry.get("display_name") or value
        mtype = (entry.get("type") or "global").lower()
        tags = ["Web Player", "Web", "Movies", "TV"]
        if mtype == "anime" or "anime" in name.lower():
            tags.insert(2, "Anime")
        if kind in ("gated", "captcha-shortlink"):
            tags.append("Browser fallback")
        if site:
            desc = (
                f"Web Player add-on for {name} from the Vega provider bundle. "
                f"Opens {site} inside Exalere so the site's own search and player can run in the embedded web player."
            )
        else:
            desc = (
                f"Web Player add-on for {name} from the Vega provider bundle. "
                "No fixed domain is known, so entries open a web lookup inside Exalere's embedded browser."
            )
        icon = entry.get("icon") or f"https://abhishekrazy.github.io/Exalere/plugins/{pid}/icon.png"
        rows.append(
            {
                "id": pid,
                "value": value,
                "name": name,
                "version": str(entry.get("version") or "1.0"),
                "icon": icon,
                "site": site,
                "kind": kind,
                "reason": tri.get("reason") or "",
                "description": desc,
                "tags": tags,
            }
        )

    lines = [
        "// GENERATED FILE - DO NOT EDIT BY HAND.",
        "// Source: .tmp_vega/vega-providers-main manifest/urls + docs/vega-triage.json",
        "// Regenerate: python tool/generate_vega_web_providers.py",
        "",
        "/// A Vega provider shipped with a browser-based fallback instead of a",
        "/// dedicated native scraper.",
        "class VegaWebProviderData {",
        "  final String id;",
        "  final String upstreamValue;",
        "  final String displayName;",
        "  final String version;",
        "  final String iconUrl;",
        "  final String siteUrl;",
        "  final String kind;",
        "  final String reason;",
        "  final String description;",
        "  final List<String> tags;",
        "",
        "  const VegaWebProviderData({",
        "    required this.id,",
        "    required this.upstreamValue,",
        "    required this.displayName,",
        "    required this.version,",
        "    required this.iconUrl,",
        "    required this.siteUrl,",
        "    required this.kind,",
        "    required this.reason,",
        "    required this.description,",
        "    required this.tags,",
        "  });",
        "",
        "  static VegaWebProviderData? byId(String id) {",
        "    final key = id.trim().toLowerCase();",
        "    for (final entry in all) {",
        "      if (entry.id == key) return entry;",
        "    }",
        "    return null;",
        "  }",
        "",
        "  static VegaWebProviderData? byUpstreamValue(String value) {",
        "    for (final entry in all) {",
        "      if (entry.upstreamValue == value) return entry;",
        "    }",
        "    return null;",
        "  }",
        "",
        "  static const List<VegaWebProviderData> all = [",
    ]
    for r in rows:
        lines.extend(
            [
                "    VegaWebProviderData(",
                f"      id: {dart_str(r['id'])},",
                f"      upstreamValue: {dart_str(r['value'])},",
                f"      displayName: {dart_str(r['name'])},",
                f"      version: {dart_str(r['version'])},",
                f"      iconUrl: {dart_str(r['icon'])},",
                f"      siteUrl: {dart_str(r['site'])},",
                f"      kind: {dart_str(r['kind'])},",
                f"      reason: {dart_str(r['reason'])},",
                f"      description: {dart_str(r['description'])},",
                "      tags: [" + ", ".join(dart_str(t) for t in r["tags"]) + "],",
                "    ),",
            ]
        )
    lines.extend(["  ];", "}", ""])

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(lines))
    try:
        subprocess.run(
            f'dart format "{OUT}"',
            shell=True,
            check=False,
            capture_output=True,
        )
    except Exception:
        pass

    # Keep the checked-in store catalogs in sync so remote catalog refreshes
    # also advertise the web-player fallbacks.
    for catalog_rel, docs in (
        ("community_addons.json", False),
        (os.path.join("docs", "plugins.json"), True),
    ):
        catalog_path = os.path.join(ROOT, catalog_rel)
        try:
            catalog = json.load(open(catalog_path, encoding="utf-8"))
        except Exception:
            continue
        by_id = {item["id"]: item for item in catalog if isinstance(item, dict) and "id" in item}
        manifest_by_value = {entry["value"]: entry for entry in manifest}
        for upstream_value, app_id in NATIVE.items():
            if app_id in by_id:
                continue
            native_entry = manifest_by_value.get(upstream_value, {})
            native_name = native_entry.get("display_name") or app_id
            by_id[app_id] = {
                "id": app_id,
                "name": native_name,
                "description": f"Native Exalere engine ported from the Vega provider {native_name}.",
                "manifestUrl": f"{app_id}://engine",
                "icon": native_entry.get("icon")
                or f"https://abhishekrazy.github.io/Exalere/plugins/{app_id}/icon.png",
                "author": "Vega / Exalere Community",
                "isFeatured": False,
                "tags": ["Movies", "TV", "Vega"],
                "version": str(native_entry.get("version") or "1.0"),
            }
        for r in rows:
            entry = {
                "id": r["id"],
                "name": r["name"],
                "description": r["description"],
                "manifestUrl": f"{r['id']}://engine",
                "icon": r["icon"],
                "author": "Vega / Exalere Community",
                "isFeatured": False,
                "tags": list(r["tags"]),
                "version": r["version"],
            }
            if docs:
                entry["tags"] = ["Web Player"] + [t for t in entry["tags"] if t != "Web Player"]
            by_id[r["id"]] = entry
        merged = list(by_id.values())
        with open(catalog_path, "w", encoding="utf-8", newline="\n") as fh:
            json.dump(merged, fh, indent=2, ensure_ascii=False)
            fh.write("\n")
    print(f"Wrote {OUT} with {len(rows)} web fallback providers (native {len(NATIVE)}, total {len(rows) + len(NATIVE)}).")


if __name__ == "__main__":
    main()
