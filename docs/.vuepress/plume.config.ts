import { defineThemeConfig } from "vuepress-theme-plume";
import { menu } from "./sections";

/**
 * @see https://theme-plume.vuejs.press/config/basic/
 */
export default defineThemeConfig({
  logo: "/images/needle.svg",

  appearance: true, // Configure Dark Mode

  social: [
    {
      icon: "github",
      link: "https://github.com/SpechtLabs/needle",
    },
  ],
  navbarSocialInclude: ["github"],
  aside: true,

  prevPage: true,
  nextPage: true,
  createTime: false,
  backToTop: false,

  footer: {
    message:
      '<a target="_self" href="https://specht-labs.de/impressum/">Impressum</a> - <a target="_self" href="https://specht-labs.de/datenschutz/">Datenschutz</a> - Powered by <a target="_blank" href="https://v2.vuepress.vuejs.org/">VuePress</a>',
    copyright:
      '&#169; Cedric Specht - <a target="_self" href="https://specht-labs.de/">Specht Labs</a>',
  },

  /**
   * @see https://theme-plume.vuejs.press/config/basic/#profile
   */
  profile: {
    avatar: "/images/specht-labs-rounded.png",
    name: "Specht Labs",
    description:
      "SpechtLabs is dedicated to building robust, scalable, and high-performance software.",
    // circle: true,
    location: "Hamburg, Germany",
    //    organization: 'foobar',
  },

  navbar: [
    // Without icons, or the bar doesn't fit on a small laptop.
    ...menu.map(({ text, items }) => ({ text, link: items[0].link })),
  ],
});
