# CETPRO IISEP — app Android

App en Flutter para el backend [iisep-backend](https://github.com/mcastillocho/iisep-backend).
Se conecta por defecto a `https://iisep.kodice.net.pe` con tokens Sanctum.

| Perfil | Pantallas |
|---|---|
| Personal | Asistencias, matrículas, aperturas, oferta académica, sedes y aulas, resumen |
| Docente | Pase de lista, mis clases y sus alumnos |
| Estudiante | Mis cursos, asistencias, preinscripción |
| Apoderado | Cursos y asistencias de sus estudiantes, preinscripción |

Todos pueden cambiar su contraseña en «Mi cuenta».

## Compilar

```
flutter pub get
flutter build apk --release
```

Otro servidor: `--dart-define=API_URL=http://host:puerto`. Datos de ejemplo sin
servidor: `--dart-define=API_URL=demo`.

## Pruebas

`flutter test`. Las pruebas contra un backend **local** recién sembrado (escriben
datos) se activan con la variable `IISEP_API`.

## Pendiente

- Asistencia cruzada (alumno de otra apertura): se conserva si ya existe, pero la app aún no la registra.
- Crear y editar docentes, personal, alumnos y carreras de cada alumno.
