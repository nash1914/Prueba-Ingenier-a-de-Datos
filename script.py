import pandas as pd

# 1. Definir la ruta del archivo de entrada y salida
archivo_excel = 'Prueba Tecnica.xlsx'  # Cambia esto por el nombre de tu archivo
archivo_csv = 'rachas.csv'

try:
    # 2. Leer el archivo XLSX y convertirlo en un DataFrame
    # Por defecto lee la primera hoja. Puedes usar sheet_name='Hoja1' si es necesario.
    df = pd.read_excel(archivo_excel)

    # 3. Mostrar las primeras filas en la consola para verificar
    print("Lectura exitosa. Aquí tienes una vista previa de los datos:")
    print(df.head())

    # 4. Generar el archivo CSV
    # index=False evita que se guarde una columna extra con los números de fila
    df.to_csv(archivo_csv, index=False, encoding='utf-8')

    print(f"\n¡Proceso terminado! Se ha creado el archivo: {archivo_csv}")

except FileNotFoundError:
    print(f"Error: No se encontró el archivo '{archivo_excel}'. Asegúrate de que esté en la misma carpeta.")
except Exception as e:
    print(f"Ocurrió un error inesperado: {e}")