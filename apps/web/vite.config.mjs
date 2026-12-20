import { defineConfig } from 'vite';
import { fileURLToPath } from 'node:url';
const webRoot = fileURLToPath(new URL('.', import.meta.url));
export default defineConfig({root:webRoot,envDir:webRoot,server:{host:'127.0.0.1',port:5173,strictPort:true}});
