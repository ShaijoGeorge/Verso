import { fetchPublishedReleases } from "../lib/github.mjs";

export const config = {
  path: "/api/releases",
  method: ["GET"]
};

export default async function handler() {
  try {
    const releases = await fetchPublishedReleases();
    const items = releases.map(({ apkId: _apkId, ...rest }) => rest);

    return Response.json(
      { items },
      {
        headers: {
          "Cache-Control": "public, max-age=120",
          "Netlify-CDN-Cache-Control": "public, durable, max-age=300, stale-while-revalidate=600"
        }
      }
    );
  } catch (err) {
    console.error("Failed to load releases:", err);
    return Response.json(
      { error: "Unable to load releases right now." },
      {
        status: 502,
        headers: {
          "Cache-Control": "no-store"
        }
      }
    );
  }
}
