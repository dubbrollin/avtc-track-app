// Builds tw.css (the page styles) ahead of time, instead of loading cdn.tailwindcss.com in every browser.
// Rebuild after changing classes in any page:  npx tailwindcss@3.4.17 -c tailwind.config.js -i tw-src.css -o tw.css --minify
module.exports = {
  content: ['./*.html', './*.js', '!./tailwind.config.js', '!./sw.js'],
  theme: { extend: {} },
  plugins: [],
};
