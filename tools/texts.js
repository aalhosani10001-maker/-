// يطبع كل الجمل المنطوقة كقائمة (تستعملها خطوة صنع الأصوات)
const fs = require('fs'), vm = require('vm'), path = require('path');
const W = path.join(__dirname, '..', 'web');
const ctx = { console, module: undefined };
vm.createContext(ctx);
for (const f of ['data.js', 'texts.js']) vm.runInContext(fs.readFileSync(path.join(W, f), 'utf8').replace(/^const (\w+)/gm, 'var $1').replace(/^function /gm, 'function '), ctx);
const out = vm.runInContext('allTexts()', ctx);
fs.writeFileSync(process.argv[2] || '/dev/stdout', JSON.stringify(out, null, 0));
