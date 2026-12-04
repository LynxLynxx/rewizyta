import { assertEquals, assertThrows } from 'jsr:@std/assert@1';
import { namesUrl, readSources, renderDefaultNames, serviceTypeTemplates, snakeCase } from './generate_names.ts';

Deno.test('default_names.ts matches app_pl.arb and default_catalog.dart (run `deno task catalog:names`)', async () => {
  assertEquals(await Deno.readTextFile(namesUrl), renderDefaultNames(...(await readSources())));
});

Deno.test('serviceTypeTemplates reads the enum values in order', () => {
  const dart = `enum TradeTemplate(final List<ServiceTypeTemplate> serviceTypes) {
  chimney([ServiceTypeTemplate.chimneyInspection]),
}

enum ServiceTypeTemplate({required final int cycleMonths}) {
  chimneyInspection(cycleMonths: 12),
  gasCheck(cycleMonths: 6),
}`;
  assertEquals(serviceTypeTemplates(dart), ['chimneyInspection', 'gasCheck']);
});

Deno.test('snakeCase matches the stored template_key', () => {
  assertEquals(snakeCase('chimneySweepSolid'), 'chimney_sweep_solid');
});

Deno.test('renderDefaultNames throws for a template without a name', () => {
  const dart = 'enum ServiceTypeTemplate({required final int cycleMonths}) {\n  gasCheck(cycleMonths: 6),\n}';
  assertThrows(() => renderDefaultNames({}, dart), Error, 'catalogServiceTypeGasCheck');
});
