"""Package only the desktop application, quick start and notices."""
import sys
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED

source = Path(sys.argv[1])
with ZipFile('dist/Fusion-Overdrive-Desktop-04.zip', 'w', ZIP_DEFLATED) as archive:
    archive.write('dist/Fusion-Overdrive.exe', 'Fusion-Overdrive.exe')
    archive.write('desktop/Play.txt', 'Play.txt')
    archive.write(source / 'LICENSE', 'mGBA-LICENSE.txt')
    archive.write(source / 'src/third-party/inih/LICENSE.txt', 'inih-LICENSE.txt')
