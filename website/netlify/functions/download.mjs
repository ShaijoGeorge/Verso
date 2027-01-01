import { GITHUB_REPO, buildGitHubHeaders, fetchPublishedReleases } from "../lib/github.mjs";

export const config = {
  path: "/api/download",
  method: ["GET", "HEAD"]
};

export default async function handler(req) {
  try {
    const url = new URL(req.url);
    const assetParam = url.searchParams.get("asset");

    if (assetParam !== null && !/^\d+$/.test(assetParam)) {
      return new Response("Invalid asset parameter.", {
        status: 400,
        headers: { "Cache-Control": "no-store" }
      });
    }

    const releases = await fetchPublishedReleases();
    let targetAssetId = null;

    if (assetParam !== null) {
      const requestedId = Number(assetParam);
      const match = releases.find(r => r.apkId === requestedId);
      if (!match) {
        return new Response("Release asset not found.", {
          status: 404,
          headers: { "Cache-Control": "no-store" }
        });
      }
      targetAssetId = match.apkId;
    } else {
      const latestWithApk = releases.find(r => r.apkId !== null);
      if (!latestWithApk) {
        return new Response("No release APK available.", {
          status: 404,
          headers: { "Cache-Control": "no-store" }
        });
      }
      targetAssetId = latestWithApk.apkId;
    }

    const assetRes = await fetch(
      `https://api.github.com/repos/${GITHUB_REPO}/releases/assets/${targetAssetId}`,
      {
        headers: buildGitHubHeaders("application/octet-stream"),
        redirect: "manual"
      }
    );

    const location = assetRes.headers.get("location");
    if (assetRes.status >= 300 && assetRes.status < 400 && location && location.startsWith("https://")) {
      return new Response(null, {
        status: 302,
        headers: {
          Location: location,
          "Cache-Control": "no-store"
        }
      });
    }

    return new Response("Unable to resolve download URL.", {
      status: 502,
      headers: { "Cache-Control": "no-store" }
    });
  } catch (err) {
    console.error("Failed to resolve APK download:", err);
    return new Response("Unable to resolve download URL right now.", {
      status: 502,
      headers: { "Cache-Control": "no-store" }
    });
  }
}
