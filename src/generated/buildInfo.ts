// 由 scripts/build-info.mjs 在 build/dev 前生成，请勿手改
export const buildInfo = {
  "version": "0.9.5",
  "commit": "973f5fc",
  "commitTime": "2026-11-23T13:06:06+08:00",
  "buildTime": "2026-11-29T02:55:56.809Z",
  "releaseNotes": "## v0.9.5\n\n辅食照片支持从手机相册导入，不再只能拍照。\n\n### 新增\n\n- **相册导入照片**：记辅食时照片区域提供「拍照」和「从相册选」两个入口，拍完或选完都可以「重新拍 / 从相册选」替换。\n- **为什么**：之前照片入口带 `capture=\"environment\"`，手机上只能调相机，从相册选不了图；老人经常想用之前拍好的照片记录，不方便。"
} as const
