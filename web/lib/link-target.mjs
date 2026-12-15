// Where a Markdown link in the site may point (issue #229 review K1: the renderer accepted any URL scheme). Plain
// JavaScript, so the site's tests can check it without React.
//
// `#id` stays on the page (the doc shell follows the hash), `/path` is a site path, http(s) and mailto leave the site.
// Anything else (a relative file, a javascript: or data: URL) is not a link: the caller shows its text. The shared doc
// groups resolve their relative links at build time (scripts/doc-groups.mjs).
export function linkTarget(href, site = (p) => p) {
  const h = String(href ?? '').trim();
  if (/^#[A-Za-z0-9_-]+$/.test(h)) return { href: h, external: false };
  if (/^\/(?!\/)/.test(h)) return { href: site(h), external: false };
  if (/^(https?:\/\/|mailto:)[^\s"'<>]+$/i.test(h)) return { href: h, external: true };
  return null;
}
