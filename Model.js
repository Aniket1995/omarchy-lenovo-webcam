.pragma library

function parseStatus(rawText) {
  if (!rawText || typeof rawText !== "string") return null;
  try {
    var trimmed = rawText.trim();
    if (!trimmed.startsWith("{")) return null;
    return JSON.parse(trimmed);
  } catch (e) {
    return null;
  }
}
