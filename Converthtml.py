import os
import base64
import re
from typing import List, Dict


class Buscador:
    """busca los archivos HTML en rutas."""

    def __init__(self, paths: List[str]):
        self.paths = paths

    def get_html_files(self) -> List[str]:
        html_files = []
        for path in self.paths:
            if os.path.isfile(path) and path.endswith(".html"):
                html_files.append(path)
            elif os.path.isdir(path):
                for root, _, files in os.walk(path):
                    for f in files:
                        if f.endswith(".html"):
                            html_files.append(os.path.join(root, f))
        return html_files


class Conversor:
    """Convierte las imágenes a base64."""

    @staticmethod
    def to_base64(image_path: str) -> str:
        with open(image_path, "rb") as img_file:
            encoded = base64.b64encode(img_file.read()).decode("utf-8")
        ext = image_path.split(".")[-1]
        return f"data:image/{ext};base64,{encoded}"


class Generador:
    """Procesa un archivo HTML: reemplaza imágenes por base64 y genera nuevo archivo."""

    IMG_PATTERN = re.compile(r'<img\s+[^>]*src="([^"]+)"')

    def __init__(self, file_path: str, output_dir: str = "output_html"):
        self.file_path = file_path
        self.output_dir = output_dir
        os.makedirs(self.output_dir, exist_ok=True)

    def process(self) -> Dict[str, Dict[str, str]]:
        results = {"success": {}, "fail": {}}

        with open(self.file_path, "r", encoding="utf-8") as f:
            content = f.read()

        def replace_src(match):
            src = match.group(1)
            img_path = os.path.join(os.path.dirname(self.file_path), src)
            try:
                new_src = ImageProcessor.to_base64(img_path)
                results["success"][src] = "Processed"
                return match.group(0).replace(src, new_src)
            except Exception as e:
                results["fail"][src] = str(e)
                return match.group(0)

        new_content = self.IMG_PATTERN.sub(replace_src, content)

        new_file = os.path.join(self.output_dir, os.path.basename(self.file_path))
        with open(new_file, "w", encoding="utf-8") as f:
            f.write(new_content)

        return results


class Pipeline:
    """Orquestador"""

    def __init__(self, paths: List[str]):
        self.paths = paths

    def run(self) -> Dict[str, Dict[str, str]]:
        global_results = {"success": {}, "fail": {}}
        finder = Buscador(self.paths)
        html_files = finder.get_html_files()

        for file in html_files:
            processor = Generador(file)
            results = processor.process()
            global_results["success"].update(results["success"])
            global_results["fail"].update(results["fail"])

        return global_results


if __name__ == "__main__":
    # Ejemplo de uso
    paths = ["./html_files", "./ejemplo.html"]
    pipeline = Pipeline(paths)
    report = pipeline.run()
    print(report)