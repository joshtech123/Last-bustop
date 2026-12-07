import { loadHumanPackage, HumanAvatar, DEFAULT_HUMAN } from './node_modules/humanforge/src/human/runtime.ts';
import { exportHumanGLB } from './node_modules/humanforge/src/human/export.ts';
window.build = async (cfg) => {
  const pkg = await loadHumanPackage('./human');
  const av = new HumanAvatar(pkg);
  await av.setConfig({ ...DEFAULT_HUMAN, ...cfg });
  const bytes = await exportHumanGLB(av);
  let s = ''; for (let i = 0; i < bytes.length; i += 32768) s += String.fromCharCode(...bytes.subarray(i, i + 32768));
  return { b64: btoa(s), skins: pkg.manifest.skins.length };
};
