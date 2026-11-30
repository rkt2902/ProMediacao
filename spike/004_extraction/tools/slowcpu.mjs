// Emula um CPU ~4x mais lento: todas as threads do Chromium ficam presas a 1 nucleo, com partilhado com 3 processos que gasta CPU (calibrado: benchmark de 3e8 iteracoes 508 ms -> ~2200 ms).
// O CDP Emulation.setCPUThrottlingRate NAO abranda Web Workers, onde corre o tesseract.js (medido: worker 536 ms -> 516 ms com 4x); por isso usa-se isto.
import { spawn, execSync } from 'child_process';
export function startBurner(core = 3, n = 3) { const l = []; for (let i = 0; i < n; i++) l.push(spawn('taskset', ['-c', String(core), 'sh', '-c', 'while :; do :; done'], { stdio: 'ignore' })); return { kill: sig => l.forEach(x => x.kill(sig)) }; }
export function slowDown(core = 3, nice = 5) {
  execSync(`for p in $(pgrep -f 'chrome-headless-shell'); do for t in /proc/$p/task/*; do tid=\${t##*/}; taskset -cp ${core} $tid >/dev/null 2>&1; done; done`, { shell: '/bin/bash' });
}
