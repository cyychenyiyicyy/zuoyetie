#!/usr/bin/env node
/**
 * Syncs a Zuoyetie release (tag, title, notes, and all release assets) to Gitee.
 * Zero third-party dependencies (Node 20+ native fetch + FormData + Blob).
 *
 * Environment variables:
 *   GITEE_TOKEN  - Required Gitee Personal Access Token (never hardcode in repo!)
 *   GITEE_OWNER  - Default: x3678
 *   GITEE_REPO   - Default: zuoyetie-flutter
 *
 * Usage:
 *   node tool/sync-gitee-release.cjs --tag v2.0.2 --name "作业帖 Zuoyetie v2.0.2" --body-file RELEASE_NOTES.md --assets-dir ./dist
 *   node tool/sync-gitee-release.cjs --tag v2.0.2 --from-github cyychenyiyicyy/zuoyetie
 */
'use strict';

const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const crypto = require('node:crypto');

const GITEE_API = 'https://gitee.com/api/v5';
const GITHUB_FALLBACK_MIRRORS = [
  'https://gh-proxy.com/',
  'https://ghfast.top/',
  'https://ghproxy.net/',
];

function parseArgs(argv) {
  const out = { files: [] };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--tag') out.tag = argv[++i];
    else if (a === '--name') out.name = argv[++i];
    else if (a === '--body') out.body = argv[++i];
    else if (a === '--body-file') out.bodyFile = argv[++i];
    else if (a === '--target') out.target = argv[++i];
    else if (a === '--prerelease') out.prerelease = true;
    else if (a === '--assets-dir') out.assetsDir = argv[++i];
    else if (a === '--from-github') out.fromGithub = argv[++i];
    else if (a === '--prefer-mirror') out.preferMirror = true;
    else if (a === '--owner') out.owner = argv[++i];
    else if (a === '--repo') out.repo = argv[++i];
    else if (!a.startsWith('--')) out.files.push(a);
  }
  return out;
}

async function giteeRequest(method, apiPath, { token, json, formData } = {}) {
  const sep = apiPath.includes('?') ? '&' : '?';
  const url = `${GITEE_API}${apiPath}${sep}access_token=${encodeURIComponent(token)}`;
  const init = {
    method,
    headers: { 'User-Agent': 'Zuoyetie-Gitee-Sync/2.0' },
  };
  if (json !== undefined) {
    init.headers['Content-Type'] = 'application/json';
    init.body = JSON.stringify(json);
  } else if (formData !== undefined) {
    init.body = formData;
  }
  const res = await fetch(url, init);
  const text = await res.text();
  let data = null;
  try {
    data = text ? JSON.parse(text) : null;
  } catch {
    data = text;
  }
  return { ok: res.ok, status: res.status, data };
}

async function fetchGithubRelease(ghRepo, tag) {
  const url = `https://api.github.com/repos/${ghRepo}/releases/tags/${encodeURIComponent(tag)}`;
  const headers = {
    Accept: 'application/vnd.github+json',
    'User-Agent': 'Zuoyetie-Gitee-Sync/2.0',
  };
  if (process.env.GH_TOKEN || process.env.GITHUB_TOKEN) {
    headers.Authorization = `Bearer ${process.env.GH_TOKEN || process.env.GITHUB_TOKEN}`;
  }
  const res = await fetch(url, { headers });
  if (!res.ok) {
    throw new Error(`Failed to fetch GitHub release ${ghRepo}@${tag}: HTTP ${res.status}`);
  }
  return res.json();
}

async function downloadFile(url, destPath, { expectedSize = 0, expectedSha256 = '', preferMirror = false } = {}) {
  const mirrors = url.startsWith('https://github.com/')
    ? GITHUB_FALLBACK_MIRRORS.map((m) => `${m}${url}`)
    : [];
  const candidates = preferMirror ? [...mirrors, url] : [url, ...mirrors];
  const errors = [];
  for (const cand of candidates) {
    try {
      const res = await fetch(cand, {
        headers: { 'User-Agent': 'Zuoyetie-Gitee-Sync/2.0' },
        redirect: 'follow',
        signal: AbortSignal.timeout(180000),
      });
      if (!res.ok) {
        errors.push(`${cand}: HTTP ${res.status}`);
        continue;
      }
      const ctype = (res.headers.get('content-type') || '').toLowerCase();
      if (ctype.includes('text/html')) {
        errors.push(`${cand}: returned HTML`);
        continue;
      }
      const buf = Buffer.from(await res.arrayBuffer());
      if (expectedSize > 0 && buf.length !== expectedSize) {
        errors.push(`${cand}: size ${buf.length} != ${expectedSize}`);
        continue;
      }
      if (expectedSha256) {
        const actual = crypto.createHash('sha256').update(buf).digest('hex').toLowerCase();
        if (actual !== expectedSha256.toLowerCase()) {
          errors.push(`${cand}: sha256 mismatch`);
          continue;
        }
      }
      fs.writeFileSync(destPath, buf);
      return buf.length;
    } catch (e) {
      errors.push(`${cand}: ${e.cause?.message || e.message || e}`);
    }
  }
  throw new Error(`Download failed for ${url}: ${errors.join(' | ')}`);
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const token = (process.env.GITEE_TOKEN || '').trim();
  const owner = (args.owner || process.env.GITEE_OWNER || 'x3678').trim();
  const repo = (args.repo || process.env.GITEE_REPO || 'zuoyetie-flutter').trim();
  const tag = (args.tag || '').trim();

  if (!token) {
    console.error('Missing GITEE_TOKEN environment variable.');
    process.exit(2);
  }
  if (!tag) {
    console.error('Missing required --tag argument.');
    process.exit(2);
  }

  let releaseName = args.name || `作业帖 Zuoyetie ${tag}`;
  let releaseBody = args.body || '';
  if (args.bodyFile && fs.existsSync(args.bodyFile)) {
    releaseBody = fs.readFileSync(args.bodyFile, 'utf8');
  }
  let prerelease = Boolean(args.prerelease);
  const targetCommitish = args.target || tag;

  const filesToUpload = [];
  for (const f of args.files) {
    if (fs.existsSync(f) && fs.statSync(f).isFile()) filesToUpload.push(path.resolve(f));
  }
  if (args.assetsDir && fs.existsSync(args.assetsDir)) {
    for (const ent of fs.readdirSync(args.assetsDir, { withFileTypes: true })) {
      if (ent.isFile()) filesToUpload.push(path.join(path.resolve(args.assetsDir), ent.name));
    }
  }

  let tempDir = '';
  try {
    if (args.fromGithub) {
      console.log(`Fetching release metadata from GitHub ${args.fromGithub}@${tag}...`);
      const ghRel = await fetchGithubRelease(args.fromGithub, tag);
      if (!args.name && ghRel.name) releaseName = ghRel.name;
      if (!releaseBody && ghRel.body) releaseBody = ghRel.body;
      prerelease = Boolean(ghRel.prerelease);

      if (filesToUpload.length === 0 && Array.isArray(ghRel.assets) && ghRel.assets.length > 0) {
        tempDir = fs.mkdtempSync(path.join(os.tmpdir(), 'zyt-gitee-rel-'));
        for (const asset of ghRel.assets) {
          if (!asset.name || !asset.browser_download_url) continue;
          const dest = path.join(tempDir, path.basename(asset.name));
          const digest = /^sha256:([a-f0-9]{64})$/i.test(asset.digest || '') ? asset.digest.slice(7) : '';
          console.log(`Downloading ${asset.name} (${asset.size || 0} bytes)...`);
          await downloadFile(asset.browser_download_url, dest, {
            expectedSize: Number(asset.size || 0),
            expectedSha256: digest,
            preferMirror: Boolean(args.preferMirror),
          });
          filesToUpload.push(dest);
        }
      }
    }

    if (!releaseBody.trim()) {
      releaseBody = `作业帖 ${tag} 发布版本（同步自 GitHub）。`;
    }

    // Check if Gitee release already exists for this tag
    const existing = await giteeRequest(
      'GET',
      `/repos/${encodeURIComponent(owner)}/${encodeURIComponent(repo)}/releases/tags/${encodeURIComponent(tag)}`,
      { token }
    );

    let releaseId;
    if (existing.ok && existing.data?.id) {
      releaseId = existing.data.id;
      console.log(`Updating existing Gitee release #${releaseId} for ${tag}...`);
      const upd = await giteeRequest(
        'PATCH',
        `/repos/${encodeURIComponent(owner)}/${encodeURIComponent(repo)}/releases/${releaseId}`,
        {
          token,
          json: {
            tag_name: tag,
            name: releaseName,
            body: releaseBody,
            prerelease,
          },
        }
      );
      if (!upd.ok) {
        throw new Error(`Failed to update Gitee release (${upd.status}): ${JSON.stringify(upd.data)}`);
      }
    } else {
      console.log(`Creating Gitee release ${owner}/${repo}@${tag}...`);
      const created = await giteeRequest(
        'POST',
        `/repos/${encodeURIComponent(owner)}/${encodeURIComponent(repo)}/releases`,
        {
          token,
          json: {
            tag_name: tag,
            name: releaseName,
            body: releaseBody,
            prerelease,
            target_commitish: targetCommitish,
          },
        }
      );
      if (!created.ok || !created.data?.id) {
        // Handle race if a concurrent workflow created the same Gitee release simultaneously
        const retry = await giteeRequest(
          'GET',
          `/repos/${encodeURIComponent(owner)}/${encodeURIComponent(repo)}/releases/tags/${encodeURIComponent(tag)}`,
          { token }
        );
        if (retry.ok && retry.data?.id) {
          releaseId = retry.data.id;
          console.log(`Found concurrently created Gitee release #${releaseId} for ${tag}, updating...`);
          await giteeRequest(
            'PATCH',
            `/repos/${encodeURIComponent(owner)}/${encodeURIComponent(repo)}/releases/${releaseId}`,
            {
              token,
              json: {
                tag_name: tag,
                name: releaseName,
                body: releaseBody,
                prerelease,
              },
            }
          );
        } else {
          throw new Error(`Failed to create Gitee release (${created.status}): ${JSON.stringify(created.data)}`);
        }
      } else {
        releaseId = created.data.id;
      }
    }

    // List existing attach_files on this release so uploads are idempotent
    const attachRes = await giteeRequest(
      'GET',
      `/repos/${encodeURIComponent(owner)}/${encodeURIComponent(repo)}/releases/${releaseId}/attach_files`,
      { token }
    );
    const existingAttachments = Array.isArray(attachRes.data) ? attachRes.data : [];

    for (const filePath of filesToUpload) {
      const fileName = path.basename(filePath);
      const buf = fs.readFileSync(filePath);
      const dup = existingAttachments.find((a) => a.name === fileName);
      if (dup) {
        if (Number(dup.size) === buf.length) {
          console.log(`Skipping unchanged attachment: ${fileName} (${buf.length} bytes)`);
          continue;
        }
        console.log(`Replacing changed attachment: ${fileName} (old id=${dup.id})...`);
        await giteeRequest(
          'DELETE',
          `/repos/${encodeURIComponent(owner)}/${encodeURIComponent(repo)}/releases/${releaseId}/attach_files/${dup.id}`,
          { token }
        );
      }

      console.log(`Uploading ${fileName} (${buf.length} bytes) to Gitee release #${releaseId}...`);
      const form = new FormData();
      form.append('file', new Blob([buf]), fileName);
      const up = await giteeRequest(
        'POST',
        `/repos/${encodeURIComponent(owner)}/${encodeURIComponent(repo)}/releases/${releaseId}/attach_files`,
        { token, formData: form }
      );
      if (!up.ok) {
        throw new Error(`Failed to upload ${fileName} (${up.status}): ${JSON.stringify(up.data)}`);
      }
    }

    console.log(`Gitee release sync complete: https://gitee.com/${owner}/${repo}/releases/tag/${tag}`);
  } finally {
    if (tempDir && fs.existsSync(tempDir)) {
      fs.rmSync(tempDir, { recursive: true, force: true });
    }
  }
}

main().catch((err) => {
  console.error(err.message || err);
  process.exit(1);
});
