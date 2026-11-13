import 'dotenv/config';
import { DatabaseSync } from 'node:sqlite';
import { statfs, readdir, stat } from 'node:fs/promises';
import path from 'node:path';
import { config } from '../src/media/config.js';
const {root}=config();
const space=await statfs(root);
async function bytes(dir) { let total=0; for(const item of await readdir(dir,{withFileTypes:true})) { if(item.isSymbolicLink())continue; const p=path.join(dir,item.name); total+=item.isDirectory()?await bytes(p):(await stat(p)).size; } return total; }
const db=new DatabaseSync(path.join(root,'index.sqlite'),{readOnly:true});
console.log(JSON.stringify({root,freeBytes:space.bavail*space.bsize,mediaDirectoryBytes:await bytes(root),states:db.prepare('SELECT state,COUNT(*) AS files, SUM(bytes) AS bytes FROM media GROUP BY state').all()},null,2));db.close();
