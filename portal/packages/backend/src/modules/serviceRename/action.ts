import { resolveSafeChildPath } from '@backstage/backend-plugin-api';
import { createTemplateAction } from '@backstage/plugin-scaffolder-node';
import { promises as fs } from 'node:fs';
import path from 'node:path';

// The same rule as scripts/new-service.sh: a lowercase DNS label.
export const SERVICE_NAME_PATTERN = /^[a-z0-9]([a-z0-9-]*[a-z0-9])?$/;
export const SERVICE_NAME_MAX_LENGTH = 63;

export function isServiceName(name: string): boolean {
  return (
    name.length <= SERVICE_NAME_MAX_LENGTH && SERVICE_NAME_PATTERN.test(name)
  );
}

// The same two replacements as scripts/new-service.sh, in the same order:
// the module path first, then the remaining uses of the template name.
export function renameContent(content: string, name: string): string {
  return content
    .split('templates/go-service')
    .join(`services/${name}`)
    .split('go-service')
    .join(name);
}

async function listFiles(dir: string): Promise<string[]> {
  const files: string[] = [];
  for (const entry of await fs.readdir(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      files.push(...(await listFiles(full)));
    } else if (entry.isFile()) {
      files.push(full);
    }
  }
  return files;
}

export function createServiceRenameAction() {
  return createTemplateAction({
    id: 'platform:service:rename',
    description:
      'Replaces the template name go-service with the service name in every file under a path, like scripts/new-service.sh.',
    schema: {
      input: {
        name: z =>
          z
            .string()
            .describe(
              'Service name: a lowercase DNS label (a-z, 0-9 and -, at most 63 characters)',
            ),
        path: z =>
          z.string().describe('Folder to rename in, relative to the workspace'),
      },
      output: {
        changedFiles: z =>
          z
            .array(z.string())
            .describe('Changed files, relative to the workspace'),
      },
    },
    async handler(ctx) {
      const { name } = ctx.input;
      if (!isServiceName(name)) {
        throw new Error(
          `${name} is not a lowercase DNS label (a-z, 0-9 and -, at most 63 characters)`,
        );
      }

      const target = resolveSafeChildPath(ctx.workspacePath, ctx.input.path);
      const stat = await fs.stat(target).catch(() => undefined);
      if (!stat?.isDirectory()) {
        throw new Error(`${ctx.input.path} is not a folder in the workspace`);
      }

      const changedFiles: string[] = [];
      for (const file of await listFiles(target)) {
        const data = await fs.readFile(file);
        // Skip binary files.
        if (data.includes(0)) {
          continue;
        }
        const before = data.toString('utf8');
        const after = renameContent(before, name);
        if (after !== before) {
          await fs.writeFile(file, after);
          changedFiles.push(path.relative(ctx.workspacePath, file));
        }
      }

      changedFiles.sort();
      ctx.logger.info(
        `Set the name ${name} in ${changedFiles.length} files under ${ctx.input.path}`,
      );
      ctx.output('changedFiles', changedFiles);
    },
  });
}
