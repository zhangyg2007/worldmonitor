// Build-time kill switch for feed URLs unreachable from this deployment's
// egress (host with no external network). Off by default: public builds are
// unaffected. Set RSS_DROP_UNREACHABLE=true at image build time (Dockerfile
// ARG) to compile this out. See docs/data-source-availability.md (C plan).
const DROP_UNREACHABLE: boolean =
  import.meta.env.VITE_RSS_DROP_UNREACHABLE === 'true';

// Hostnames that fail from this host's egress (verified 2026-12-02 via the
// app's own /api/rss-proxy chain: 502/504 on every sample).
const UNREACHABLE_HOSTS: ReadonlySet<string> = new Set([
  'news.google.com',
  'feeds.bbci.co.uk',
  'www.bbc.com',
  'ft.com',
  'www.ft.com',
  'theguardian.com',
  'www.theguardian.com',
]);

function hostOf(rawUrl: string): string | null {
  try {
    return new URL(rawUrl).hostname;
  } catch {
    return null;
  }
}

export function isFeedUnreachable(url: string): boolean {
  if (!DROP_UNREACHABLE) return false;
  const host = hostOf(url);
  return host ? UNREACHABLE_HOSTS.has(host) : false;
}
