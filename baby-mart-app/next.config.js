const fs = require('fs');
const path = require('path');

// `npm run build:example` sets HOSTED_EXAMPLE=true to export the no-account
// sample-data example as static files for GitHub Pages, under BASE_PATH
// (/<repo>/try). The live app is the standalone server build below.
//
// The export has no server: pageExtensions drops every route.ts (the /api
// handlers), sample mode answers the app's fetches from public/sample/, and
// redirects are not supported, so they are left out.
//
// A pack (one persona, exported by packs/export_pack.mjs) carries
// pack.config.json, which locks the app to its persona in both builds.
const hostedExample = process.env.HOSTED_EXAMPLE === 'true';
const basePath = (process.env.BASE_PATH || '').replace(/\/+$/, '');
const packFile = path.join(__dirname, 'pack.config.json');
const pack = fs.existsSync(packFile) ? JSON.parse(fs.readFileSync(packFile, 'utf8')) : null;

const packEnv = pack
  ? {
      NEXT_PUBLIC_PACK_PERSONA: pack.persona,
      NEXT_PUBLIC_PACK_TITLE: pack.title,
      NEXT_PUBLIC_LIVE_GUIDE_URL: pack.liveGuideUrl || '',
    }
  : {};

const webpack = (config) => {
  config.resolve.alias['@'] = path.join(__dirname, 'src');
  return config;
};

/** @type {import('next').NextConfig} */
const nextConfig = hostedExample
  ? {
      output: 'export',
      basePath,
      trailingSlash: true,
      images: { unoptimized: true },
      // Two entries on purpose: Next 14 passes this to its app loader through a
      // query string, and a one-item list arrives as a string.
      pageExtensions: ['tsx', 'jsx'],
      reactStrictMode: true,
      env: {
        ...packEnv,
        NEXT_PUBLIC_HOSTED_EXAMPLE: 'true',
        NEXT_PUBLIC_BASE_PATH: basePath,
      },
      webpack,
    }
  : {
      output: 'standalone',
      reactStrictMode: true,
      // Next loads .env.local before this file, so a pack run locally knows here
      // whether it has a Snowflake account to go live against.
      env: {
        ...packEnv,
        NEXT_PUBLIC_LIVE_CONFIGURED: process.env.SNOWFLAKE_ACCOUNT ? 'true' : 'false',
      },
      // pack:only category
      // The Battlecards and Negotiation Brief pages became one Supplier Meeting page.
      async redirects() {
        return [
          { source: '/battlecards', destination: '/meeting', permanent: false },
          { source: '/negotiate', destination: '/meeting', permanent: false },
          { source: '/brand/:name/battlecard', destination: '/meeting/:name', permanent: false },
        ];
      },
      // pack:end
      webpack,
    };

module.exports = nextConfig;
