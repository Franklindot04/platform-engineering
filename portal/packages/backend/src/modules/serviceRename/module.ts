import { createBackendModule } from '@backstage/backend-plugin-api';
import { scaffolderActionsExtensionPoint } from '@backstage/plugin-scaffolder-node';
import { createServiceRenameAction } from './action';

// Adds the action platform:service:rename to the scaffolder, see docs/portal.md.
export const scaffolderModuleServiceRename = createBackendModule({
  pluginId: 'scaffolder',
  moduleId: 'service-rename',
  register(reg) {
    reg.registerInit({
      deps: { scaffolder: scaffolderActionsExtensionPoint },
      async init({ scaffolder }) {
        scaffolder.addActions(createServiceRenameAction());
      },
    });
  },
});
