export const GITHUB_REPO = "ShaijoGeorge/Verso";

export function getGitHubToken() {
  try {
    if (typeof Netlify !== "undefined" && Netlify.env) {
      return Netlify.env.get("GITHUB_TOKEN") || "";
    }
  } catch {
    // Fallback to process.env outside Netlify runtime
  }
  return (typeof process !== "undefined" && process.env && process.env.GITHUB_TOKEN) || "";
}

export function buildGitHubHeaders(accept = "application/vnd.github+json") {
  const headers = {
    Accept: accept,
    "X-GitHub-Api-Version": "2022-11-28",
    "User-Agent": "Verso-Homepage-Netlify"
  };
  const token = getGitHubToken();
  if (token) {
    headers.Authorization = `Bearer ${token}`;
  }
  return headers;
}

export async function fetchPublishedReleases() {
  const res = await fetch(`https://api.github.com/repos/${GITHUB_REPO}/releases?per_page=30`, {
    headers: buildGitHubHeaders("application/vnd.github+json")
  });
  if (!res.ok) {
    throw new Error(`GitHub releases request failed with status ${res.status}`);
  }
  const data = await res.json();
  if (!Array.isArray(data)) {
    throw new Error("Unexpected GitHub releases payload");
  }

  return data
    .filter(r => r && !r.draft && !r.prerelease)
    .map(r => {
      const assets = Array.isArray(r.assets) ? r.assets : [];
      const apk = assets.find(a => typeof a.name === "string" && a.name.toLowerCase().endsWith(".apk"));
      const apkId = apk && Number.isInteger(apk.id) ? apk.id : null;
      return {
        title: (r.name || r.tag_name || "Update").trim(),
        tag: (r.tag_name || "").trim(),
        publishedAt: r.published_at || "",
        body: r.body || "",
        apkId,
        apkUrl: apkId ? `/api/download?asset=${apkId}` : "",
        apkSize: apk && typeof apk.size === "number" ? apk.size : 0
      };
    });
}
