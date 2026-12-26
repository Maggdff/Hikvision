type AdvertisementPage = {
  pageTitle: string;
  pageBody: string;
  pageImageUrl: string | null;
  imageUrl: string | null;
};

const entities: Record<string, string> = {
  '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
};
const escape = (text: string) => text.replace(/[&<>"']/g, (char) => entities[char]!);

export function renderAdvertisementPage(page: AdvertisementPage): string {
  const title = escape(page.pageTitle);
  const cover = [page.pageImageUrl, page.imageUrl].find((url) => url?.startsWith('https://'));
  return `<!doctype html>
<html lang="ar" dir="rtl">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <title>${title} | VoiceUp</title>
  <style>
    *{box-sizing:border-box}
    body{margin:0;padding:32px 16px;background:#10121a;color:#f9f4ed;font-family:system-ui,sans-serif}
    main{max-width:760px;margin:auto;overflow:hidden;background:#191b26;border:1px solid #373346;border-radius:24px}
    header{padding:clamp(24px,6vw,54px);background:radial-gradient(ellipse at top right,#38264e,#191b26 72%)}
    img{width:100%;max-height:440px;object-fit:contain;display:block;background:#10121a}
    h1{margin:0;font-size:clamp(1.65rem,4vw,2.9rem);line-height:1.5;overflow-wrap:anywhere}
    article{padding:0 clamp(24px,6vw,54px) 40px;color:#f0e5dd;font-size:1.1rem;line-height:1.9;white-space:pre-wrap;overflow-wrap:anywhere;unicode-bidi:plaintext}
  </style>
</head>
<body>
  <main>
    ${cover ? `<img src="${escape(cover)}" alt="" referrerpolicy="no-referrer">` : ''}
    <header><h1>${title}</h1></header>
    ${page.pageBody ? `<article>${escape(page.pageBody)}</article>` : ''}
  </main>
</body>
</html>`;
}
