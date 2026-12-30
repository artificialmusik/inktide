# yasb-query.exe is yasb-panel.exe marked as a console program. Windows shows its
# busy cursor each time a windowed program starts, so the bar's repeated checks
# use this copy; YASB starts it without a console window.
import struct, sys
data = bytearray(open(sys.argv[1], 'rb').read())
header = struct.unpack_from('<I', data, 0x3C)[0]
assert data[header:header + 4] == b'PE\0\0'
subsystem = header + 24 + 68
assert struct.unpack_from('<H', data, subsystem)[0] == 2, 'expected a windowed program'
struct.pack_into('<H', data, subsystem, 3)
open(sys.argv[2], 'wb').write(data)
