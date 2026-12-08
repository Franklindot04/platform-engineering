import { createMockActionContext } from '@backstage/plugin-scaffolder-node-test-utils';
import { promises as fs } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import {
  createServiceRenameAction,
  isServiceName,
  renameContent,
} from './action';

describe('platform:service:rename', () => {
  let workspacePath: string;

  beforeEach(async () => {
    workspacePath = await fs.mkdtemp(path.join(os.tmpdir(), 'service-rename-'));
    const dir = path.join(workspacePath, 'services', 'orders');
    await fs.mkdir(path.join(dir, 'chart'), { recursive: true });
    await fs.writeFile(
      path.join(dir, 'go.mod'),
      'module github.com/Franklindot04/platform-engineering/templates/go-service\n',
    );
    await fs.writeFile(
      path.join(dir, 'chart', 'values.yaml'),
      'image:\n  repository: go-service\nroute:\n  hostname: go-service.platform.test\n',
    );
    await fs.writeFile(path.join(dir, 'main_test.go'), 'package main\n');
    await fs.writeFile(
      path.join(dir, 'binary'),
      Buffer.from([0x00, ...Buffer.from('go-service')]),
    );
  });

  afterEach(async () => {
    await fs.rm(workspacePath, { recursive: true, force: true });
  });

  it('applies both replacements in order, like new-service.sh', async () => {
    const action = createServiceRenameAction();
    const ctx = createMockActionContext({
      workspacePath,
      input: { name: 'orders', path: 'services/orders' },
    });

    await action.handler(ctx);

    const dir = path.join(workspacePath, 'services', 'orders');
    await expect(fs.readFile(path.join(dir, 'go.mod'), 'utf8')).resolves.toBe(
      'module github.com/Franklindot04/platform-engineering/services/orders\n',
    );
    await expect(
      fs.readFile(path.join(dir, 'chart', 'values.yaml'), 'utf8'),
    ).resolves.toBe(
      'image:\n  repository: orders\nroute:\n  hostname: orders.platform.test\n',
    );
    await expect(
      fs.readFile(path.join(dir, 'main_test.go'), 'utf8'),
    ).resolves.toBe('package main\n');
    // Binary files stay as they are.
    const binary = await fs.readFile(path.join(dir, 'binary'));
    expect(binary.subarray(1).toString()).toBe('go-service');
    expect(ctx.output).toHaveBeenCalledWith('changedFiles', [
      path.join('services', 'orders', 'chart', 'values.yaml'),
      path.join('services', 'orders', 'go.mod'),
    ]);
  });

  it.each(['Orders', '-orders', 'orders-', 'or_ders', '', 'a'.repeat(64)])(
    'rejects the name %p',
    async name => {
      const action = createServiceRenameAction();
      const ctx = createMockActionContext({
        workspacePath,
        input: { name, path: 'services/orders' },
      });
      await expect(action.handler(ctx)).rejects.toThrow(
        'is not a lowercase DNS label',
      );
    },
  );

  it('rejects a path outside the workspace', async () => {
    const action = createServiceRenameAction();
    const ctx = createMockActionContext({
      workspacePath,
      input: { name: 'orders', path: '../outside' },
    });
    await expect(action.handler(ctx)).rejects.toThrow();
  });

  it('rejects a path that does not exist', async () => {
    const action = createServiceRenameAction();
    const ctx = createMockActionContext({
      workspacePath,
      input: { name: 'orders', path: 'services/missing' },
    });
    await expect(action.handler(ctx)).rejects.toThrow('is not a folder');
  });
});

describe('isServiceName', () => {
  it('accepts lowercase DNS labels', () => {
    expect(isServiceName('a')).toBe(true);
    expect(isServiceName('orders-2')).toBe(true);
    expect(isServiceName('a'.repeat(63))).toBe(true);
  });
});

describe('renameContent', () => {
  it('replaces the module path before the template name', () => {
    expect(renameContent('templates/go-service go-service', 'orders')).toBe(
      'services/orders orders',
    );
  });
});
