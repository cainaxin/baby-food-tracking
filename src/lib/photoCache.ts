/**
 * data URL 照片独立缓存（localStorage 主存储塞不下大照片）。
 * 快照/本地库只存 photoUrl=null 占位，显示前用 restoreEventPhotos 补回。
 */
const KEY = 'baby-day-photo-cache-v1'
const TTL = 30 * 24 * 60 * 60 * 1000
const MAX = 120

type Entry = { url: string; ts: number }
type PhotoCache = Record<string, Entry>

function read(): PhotoCache {
  try {
    return (JSON.parse(localStorage.getItem(KEY) ?? '{}') as PhotoCache) ?? {}
  } catch {
    return {}
  }
}

function write(map: PhotoCache): void {
  const now = Date.now()
  const kept = Object.entries(map)
    .filter(([, e]) => now - e.ts < TTL)
    .sort((a, b) => b[1].ts - a[1].ts)
    .slice(0, MAX)
  try {
    localStorage.setItem(KEY, JSON.stringify(Object.fromEntries(kept)))
  } catch {
    // 空间不足：只留最新一半再试
    try {
      const half = kept.slice(0, Math.max(1, Math.floor(kept.length / 2)))
      localStorage.setItem(KEY, JSON.stringify(Object.fromEntries(half)))
    } catch {
      // ignore
    }
  }
}

/** 权威写入（保存/编辑后）：data URL 入缓存；无照片或 http(s) URL 则清缓存 */
export function putEventPhoto(id: string, photoUrl: string | null | undefined): void {
  const map = read()
  if (photoUrl && photoUrl.startsWith('data:')) {
    if (map[id]?.url === photoUrl) return
    map[id] = { url: photoUrl, ts: Date.now() }
  } else {
    if (!map[id]) return
    delete map[id]
  }
  write(map)
}

/** 快照落盘时提取：只存 data URL，不动已有条目（快照里的 null 是占位不是删除） */
export function stashEventPhotos(
  events: { id: string; photoUrl?: string | null }[],
): void {
  const map = read()
  let changed = false
  for (const e of events) {
    if (e.photoUrl && e.photoUrl.startsWith('data:') && map[e.id]?.url !== e.photoUrl) {
      map[e.id] = { url: e.photoUrl, ts: Date.now() }
      changed = true
    }
  }
  if (changed) write(map)
}

export function removeEventPhoto(id: string): void {
  const map = read()
  if (!map[id]) return
  delete map[id]
  write(map)
}

/** 显示前补回被剥离的 data URL 照片 */
export function restoreEventPhotos<T extends { id: string; photoUrl?: string | null }>(
  events: T[],
): T[] {
  const map = read()
  if (!Object.keys(map).length) return events
  return events.map((e) => {
    if (e.photoUrl) return e
    const hit = map[e.id]
    return hit ? { ...e, photoUrl: hit.url } : e
  })
}
