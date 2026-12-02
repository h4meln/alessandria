import { cp, mkdir } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { defineConfig } from 'vite';

const root = new URL('./', import.meta.url);
const assetFolders = ['cmaps', 'standard_fonts'];
const archiveLicenses = {
  'zip-js.txt': '@zip.js/zip.js/LICENSE',
  'node-unrar-js.txt': 'node-unrar-js/LICENSE.md',
};

export default defineConfig({
  root: fileURLToPath(root),
  build: { target: 'es2022' },
  plugins: [{
    name: 'pdf-assets',
    configureServer(server) {
      server.middlewares.use('/pdf', (request, response, next) => {
        const entry = request.url.split('/')[1];
        if (assetFolders.includes(entry)) {
          request.url = '/node_modules/pdfjs-dist' + request.url;
          server.middlewares.handle(request, response, next);
        } else next();
      });
    },
    async closeBundle() {
      const output = new URL('dist/pdf/', root);
      await mkdir(output, { recursive: true });
      await Promise.all(assetFolders.map(folder => cp(
        new URL('node_modules/pdfjs-dist/' + folder, root), new URL(folder, output), { recursive: true },
      )));
      const licenses = new URL('dist/licenses/', root);
      await mkdir(licenses, { recursive: true });
      await Promise.all(Object.entries(archiveLicenses).map(([name, source]) => cp(
        new URL('node_modules/' + source, root), new URL(name, licenses),
      )));
    },
  }],
});
