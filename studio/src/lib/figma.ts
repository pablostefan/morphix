export function isSafeFigmaUrl(rawUrl?: string): boolean {
  if (!rawUrl || !rawUrl.trim()) {
    return false;
  }
  try {
    const parsed = new URL(rawUrl.trim());
    if (parsed.protocol !== 'https:') {
      return false;
    }
    const host = parsed.hostname.toLowerCase();
    return host === 'figma.com' || host === 'www.figma.com';
  } catch {
    return false;
  }
}

export function buildFigmaEmbedUrl(rawUrl?: string): string | null {
  if (!isSafeFigmaUrl(rawUrl)) {
    return null;
  }
  return `https://www.figma.com/embed?embed_host=morphix&url=${encodeURIComponent(rawUrl!.trim())}`;
}
