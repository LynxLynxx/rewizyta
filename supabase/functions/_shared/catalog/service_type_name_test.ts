import { assertEquals } from 'jsr:@std/assert@1';
import { serviceTypeName, unknownServiceTypeName } from './service_type_name.ts';

Deno.test('the user name wins over the default', () => {
  assertEquals(serviceTypeName({ name: 'Kontrola komina', template_key: 'chimney_inspection' }), 'Kontrola komina');
});

Deno.test('a default without a name gets its Polish name', () => {
  assertEquals(serviceTypeName({ name: null, template_key: 'chimney_inspection' }), 'Przegląd przewodów kominowych');
});

Deno.test('an unknown template_key gets the neutral word', () => {
  const warn = console.warn;
  console.warn = () => {};
  try {
    assertEquals(serviceTypeName({ name: null, template_key: 'heat_pump_service' }), unknownServiceTypeName);
  } finally {
    console.warn = warn;
  }
});
