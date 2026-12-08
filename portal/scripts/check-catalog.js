#!/usr/bin/env node
// Checks the platform catalog without starting the portal. It reads catalog/all.yaml and every
// file its Location entities reach, validates each entity with @backstage/catalog-model, and
// fails when a relation points to an entity that is not in the catalog.
// Usage, from portal/: node scripts/check-catalog.js [path to all.yaml]

const fs = require('node:fs');
const path = require('node:path');
const YAML = require('yaml');
const {
  DefaultNamespaceEntityPolicy,
  EntityPolicies,
  FieldFormatEntityPolicy,
  NoForeignRootFieldsEntityPolicy,
  SchemaValidEntityPolicy,
  apiEntityV1alpha1Validator,
  componentEntityV1alpha1Validator,
  domainEntityV1alpha1Validator,
  groupEntityV1alpha1Validator,
  locationEntityV1alpha1Validator,
  parseEntityRef,
  resourceEntityV1alpha1Validator,
  stringifyEntityRef,
  systemEntityV1alpha1Validator,
  userEntityV1alpha1Validator,
} = require('@backstage/catalog-model');
const {
  templateEntityV1beta3Validator,
} = require('@backstage/plugin-scaffolder-common');

const root = path.resolve(__dirname, '..', '..');
const start = path.resolve(
  process.argv[2] ?? path.join(root, 'catalog', 'all.yaml'),
);

const policy = EntityPolicies.allOf([
  new DefaultNamespaceEntityPolicy(),
  new NoForeignRootFieldsEntityPolicy(),
  new FieldFormatEntityPolicy(),
  new SchemaValidEntityPolicy(),
]);

const kindValidators = [
  apiEntityV1alpha1Validator,
  componentEntityV1alpha1Validator,
  domainEntityV1alpha1Validator,
  groupEntityV1alpha1Validator,
  locationEntityV1alpha1Validator,
  resourceEntityV1alpha1Validator,
  systemEntityV1alpha1Validator,
  userEntityV1alpha1Validator,
  templateEntityV1beta3Validator,
];

// Fields that hold entity refs, with the kind to use when the ref has none.
const relationFields = [
  ['owner', 'group'],
  ['system', 'system'],
  ['domain', 'domain'],
  ['subcomponentOf', 'component'],
  ['dependsOn', undefined],
  ['dependencyOf', undefined],
  ['providesApis', 'api'],
  ['consumesApis', 'api'],
  ['memberOf', 'group'],
  ['parent', 'group'],
  ['children', 'group'],
];

const errors = [];
const entities = new Map();
const seenFiles = new Set();
const rel = file => path.relative(root, file);

function resolveTargets(file, entity) {
  const targets = [
    ...(entity.spec.target ? [entity.spec.target] : []),
    ...(entity.spec.targets ?? []),
  ];
  const files = [];
  for (const target of targets) {
    if (!target.startsWith('.')) {
      errors.push(`${rel(file)}: target ${target} must start with a dot`);
      continue;
    }
    const pattern = path.join(path.dirname(file), target);
    const matches = fs
      .globSync(pattern)
      .map(m => path.resolve(m))
      .sort();
    if (matches.length === 0) {
      errors.push(`${rel(file)}: target ${target} matches no file`);
    }
    files.push(...matches);
  }
  return files;
}

async function readFile(file) {
  if (seenFiles.has(file)) {
    return;
  }
  seenFiles.add(file);

  const docs = YAML.parseAllDocuments(fs.readFileSync(file, 'utf8'));
  for (const doc of docs) {
    if (doc.errors.length > 0) {
      errors.push(`${rel(file)}: ${doc.errors[0].message}`);
      continue;
    }
    const raw = doc.toJS();
    if (raw === null) {
      continue;
    }

    let entity;
    try {
      entity = await policy.enforce(raw);
      let known = false;
      for (const validator of kindValidators) {
        if (await validator.check(entity)) {
          known = true;
          break;
        }
      }
      if (!known) {
        throw new Error(`unknown kind ${entity.apiVersion} ${entity.kind}`);
      }
    } catch (e) {
      const name = raw?.metadata?.name ?? 'unnamed';
      errors.push(
        `${rel(file)}: ${raw?.kind ?? 'entity'} ${name}: ${e.message}`,
      );
      continue;
    }

    const ref = stringifyEntityRef(entity);
    if (entities.has(ref)) {
      errors.push(
        `${rel(file)}: ${ref} is also defined in ${entities.get(ref).file}`,
      );
      continue;
    }
    entities.set(ref, { entity, file: rel(file) });

    if (entity.kind === 'Location') {
      for (const next of resolveTargets(file, entity)) {
        await readFile(next);
      }
    }
  }
}

function checkRelations() {
  for (const [ref, { entity, file }] of entities) {
    for (const [field, defaultKind] of relationFields) {
      const value = entity.spec?.[field];
      if (value === undefined) {
        continue;
      }
      for (const target of [value].flat()) {
        let targetRef;
        try {
          targetRef = stringifyEntityRef(
            parseEntityRef(target, {
              defaultKind,
              defaultNamespace: entity.metadata.namespace,
            }),
          );
        } catch (e) {
          errors.push(`${file}: ${ref} spec.${field}: ${e.message}`);
          continue;
        }
        if (!entities.has(targetRef)) {
          errors.push(
            `${file}: ${ref} spec.${field} points to ${targetRef}, which is not in the catalog`,
          );
        }
      }
    }
  }
}

async function main() {
  if (!fs.existsSync(start)) {
    console.error(`error: ${start} not found`);
    process.exit(1);
  }
  await readFile(start);
  checkRelations();

  if (errors.length > 0) {
    for (const error of errors) {
      console.error(`error: ${error}`);
    }
    process.exit(1);
  }

  const kinds = {};
  for (const { entity } of entities.values()) {
    kinds[entity.kind] = (kinds[entity.kind] ?? 0) + 1;
  }
  const summary = Object.entries(kinds)
    .sort(([a], [b]) => a.localeCompare(b))
    .map(([kind, count]) => `${kind} ${count}`)
    .join(', ');
  console.log(
    `catalog ok: ${entities.size} entities from ${seenFiles.size} files (${summary})`,
  );
}

main().catch(e => {
  console.error(e);
  process.exit(1);
});
