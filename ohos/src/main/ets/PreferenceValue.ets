import { preferences } from '@kit.ArkData';
import { util } from '@kit.ArkTS';

const binaryPrefix = 'com.abandoft.base_kit:';
const minDartInt = BigInt('-9223372036854775808');
const maxDartInt = BigInt('9223372036854775807');
const invalidXmlText = /[\u0000-\u0008\u000b\u000c\u000e-\u001f\ufffe\uffff]/;

function binaryValue(wire: string): Uint8Array {
  return util.TextEncoder.create().encodeInto(binaryPrefix + wire);
}

function isNegativeZero(value: number): boolean {
  return value === 0 && 1 / value === -Infinity;
}

export function toArkValue(wire: string): preferences.ValueType {
  const text = wire.substring(1);
  switch (wire.charAt(0)) {
    case 's': return invalidXmlText.test(text) ? binaryValue(wire) : text;
    case 'b': return text === '1';
    case 'i': return BigInt(text);
    case 'd': {
      const value = Number(text);
      // Some devices also treat subnormal numbers as zero during comparison.
      if (value === 0) return text === '0' || text === '0.0' ? 0 : binaryValue(wire);
      // ArkData XML can round doubles to six decimal places when writing the file.
      if (Number.isFinite(value) && Number(value.toFixed(6)) === value) {
        return value;
      }
      return binaryValue(wire);
    }
    case 'l': {
      const items = JSON.parse(text) as string[];
      return items.some((item: string) => invalidXmlText.test(item)) ? binaryValue(wire) : items;
    }
    default: throw new Error('Invalid preference value');
  }
}

export function fromArkValue(value: preferences.ValueType): string | undefined {
  switch (typeof value) {
    case 'string': return 's' + value;
    case 'boolean': return value ? 'b1' : 'b0';
    case 'bigint': {
      const integer = value as bigint;
      return integer >= minDartInt && integer <= maxDartInt ? 'i' + integer.toString() : undefined;
    }
    case 'number': return isNegativeZero(value as number) ? 'd-0.0' : 'd' + value.toString();
  }
  if (Array.isArray(value)) {
    const items = value as string[];
    if (items.every((item: string) => typeof item === 'string')) return 'l' + JSON.stringify(items);
  } else if (value instanceof Uint8Array) {
    const text = util.TextDecoder.create().decodeToString(value);
    if (text.startsWith(binaryPrefix)) return text.substring(binaryPrefix.length);
  }
  return undefined;
}
