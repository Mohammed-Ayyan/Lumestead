# Lumestead Product Website

Official public product showcase, Download Centre, About, Privacy Policy, and Support website for **Lumestead** (*Your memories. Your storage. Your rules.*).

This workspace is completely isolated from the Flutter desktop/mobile client (`lib/`, `android/`, `windows/`), the deferred Flutter web preview (`web/`), and the stateless GitHub auth proxy (`services/web_auth/`).

## Stack

- Next.js (App Router, JavaScript/JSX)
- Tailwind CSS v4
- Motion (`motion/react`)
- Phosphor Icons (`@phosphor-icons/react`)

## Local Development

```bash
cd product-website
npm install
npm run dev
```

Open `http://localhost:3100`.

## Production Build & Verification

```bash
cd product-website
npm run build
npm run start
```

## Deployment

Deploy the `product-website/` directory independently to any static-capable or Node.js host (for example Vercel with Root Directory set to `product-website`, Cloudflare Pages, or Docker/Node serving `npm run start`). No database, login flow, or backend secrets are required.
