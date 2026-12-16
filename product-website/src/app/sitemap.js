export default function sitemap() {
  const routes = ["", "/downloads", "/about", "/privacy", "/support"];
  const now = new Date();
  return routes.map((route) => ({
    url: `https://lumestead.app${route}`,
    lastModified: now,
    changeFrequency: "weekly",
    priority: route === "" ? 1.0 : 0.8,
  }));
}
