"""Generate private patch records from this checkout, never embed a base ROM."""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from build import BASE_SHA1, apply_records, patch_records, verify_base


def header(path):
    rom = path.read_bytes()
    verify_base(rom)
    records = patch_records(16, rom, desktop=True)
    apply_records(rom, records)  # includes erased-space checks
    yield 'static const unsigned char expected[] = {' + ','.join(map(str, bytes.fromhex(BASE_SHA1))) + '};'
    for i, (_, data) in enumerate(records):
        yield f'static const unsigned char part{i}[] = {{'
        for j in range(0, len(data), 24):
            yield ','.join(map(str, data[j:j+24])) + ','
        yield '};'
    yield 'static void patch(unsigned char *rom) {'
    for i, (offset, _) in enumerate(records):
        yield f'    memcpy(rom + {offset}, part{i}, sizeof part{i});'
    yield '}'


if __name__ == '__main__':
    print('\n'.join(header(Path(sys.argv[1]))))
