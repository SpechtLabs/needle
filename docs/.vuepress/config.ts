import { docsKitPlugin } from "@spechtlabs/docs-kit";
import { viteBundler } from "@vuepress/bundler-vite";
import { defineUserConfig } from "vuepress";
import { plumeTheme } from "vuepress-theme-plume";

import { menu } from "./sections";

const description = "Plays the music on your own Navidrome server. For Mac, iPhone and iPad.";

export default defineUserConfig({
  // The research is for whoever works on needle. It stays on GitHub.
  pagePatterns: ["**/*.md", "!ui/research.md", "!ui/tv-research.md", "!.vuepress", "!node_modules"],

  base: "/",
  lang: "en-US",
  title: "needle",
  description,

  head: [
    ["meta", { name: "description", content: description }],
    ["link", { rel: "icon", type: "image/svg+xml", href: "/images/needle.svg" }],
  ],

  bundler: viteBundler(),
  shouldPrefetch: false,

  plugins: [
    // The components and Markdown containers shared by the SpechtLabs docs
    // sites (::: terminal, ::: cast, FileTree, Contributors, Releases, ...).
    // https://github.com/SpechtLabs/docs-kit
    docsKitPlugin({
      github: {
        // Listed repositories are fetched from the GitHub API at build time, and
        // in CI a failed fetch fails the build. No page shows them yet.
        repos: [],
      },
    }),
  ],

  theme: plumeTheme({
    docsRepo: "https://github.com/SpechtLabs/needle",
    docsDir: "docs",
    docsBranch: "main",

    editLink: true,
    lastUpdated: false,
    contributors: false,

    blog: false,

    cache: "filesystem",
    search: { provider: "local" },

    // The same on every page. sections.ts builds it from the files.
    sidebar: { "/": menu },

    markdown: {
      collapse: true,
      mermaid: true,
      image: { figure: true, lazyload: true, size: true },
    },

    watermark: false,
  }),
});
