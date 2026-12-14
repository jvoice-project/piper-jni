# Piper JNI

A JNI wrapper for [Piper](https://github.com/OHF-Voice/piper1-gpl), a fast, local neural text-to-speech system.

## Platform Support

Java >= 17 is supported.
This library aims to support the following platforms:

* Windows x86_64
* Linux x86_64/arm64 (built with Ubuntu Focal Fossa, GLIBC version 2.31)
* macOS x86_64/arm64 (built for macOS 14 Sonoma and newer)

The JAR includes the piper-jni native library, which statically links [Piper](https://github.com/OHF-Voice/piper1-gpl) and [espeak-ng](https://github.com/espeak-ng/espeak-ng). 
[ONNX Runtime](https://onnxruntime.ai) is resolved dynamically at runtime from the `com.microsoft.onnxruntime:onnxruntime` Maven dependency.

ONNX Runtime **1.22.0 or newer** is required; piper-jni refuses to load with an older version.
You may upgrade the `com.microsoft.onnxruntime:onnxruntime` dependency (or replace it with e.g. `onnxruntime_gpu`),
or point ONNX Runtime to a specific shared library using its own system properties
`-Donnxruntime.native.onnxruntime.path=/path/to/libonnxruntime.so` (or `-Donnxruntime.native.path=/path/to/dir`);
piper-jni binds to whichever ONNX Runtime library ONNX Runtime Java has loaded.

## Usage

The package is distributed through [Maven Central](https://central.sonatype.com/artifact/io.github.jvoice-project/piper-jni):

### Maven

```xml
<dependency>
    <groupId>io.github.jvoice-project</groupId>
    <artifactId>piper-jni</artifactId>
    <!-- replace $version with a specific version -->
    <version>$version</version>
</dependency>
```

### Gradle

```gradle
repositories {
    mavenCentral()
}

dependencies {
    implementation 'io.github.jvoice-project:piper-jni:+' // gets the latest version
}
```

All releases are signed with the PGP key `047A5F7D27B9F2408F31EB6D577886B2F4A44CB7`,
you can find the public key on [keys.openpgp.org](https://keys.openpgp.org/search?q=047A5F7D27B9F2408F31EB6D577886B2F4A44CB7).
To import the public key, use the following command:

```shell
gpg --keyserver keys.openpgp.org --recv-keys 047A5F7D27B9F2408F31EB6D577886B2F4A44CB7
```

You can also find the package's jar attached to each [release](https://github.com/jvoice-project/piper-jni/releases).

### Examples

```java
String textToSpeak = "Hello, world!";

// Load the native library before using PiperJNI
PiperJNI.loadLibrary();

try (var voice = PiperJNI.loadVoice(Paths.get("/path/to/en_US-lessac-medium.onnx"), Path.of("/path/to/en_US-lessac-medium.onnx.json"))) {
    int sampleRate = voice.getSampleRate();
    short[] samples = voice.textToAudio(textToSpeak);
    // Do something with the samples...
}
```

### Audio Output Specification

When synthesizing text, the Java API layer produces audio with the following specification:

| Attribute              | Value / Format                                                                             |
|:-----------------------|:-------------------------------------------------------------------------------------------|
| **Container / Header** | Raw PCM stream (no header). Wrap with `AudioSystem.write` for RIFF WAV (`.wav`).           |
| **Data Type**          | `short[]` (Java 16-bit primitive array)                                                    |
| **Encoding Format**    | 16-bit Signed Linear PCM (`PCM_SIGNED`)                                                    |
| **Sample Value Range** | `-32768` to `32767`                                                                        |
| **Channels**           | **1** (Mono)                                                                               |
| **Sample Rate**        | Model-dependent, retrieved via `voice.getSampleRate()` (e.g. `22050`, `16000`, `24000` Hz) |
| **Endianness**         | Host native in memory; **Little-Endian** when serialized to `.wav` file                    |

### Logging

piper-jni logs through `System.Logger`, so the messages end up in whatever logging framework your application
uses (`java.util.logging` by default, or e.g. SLF4J or Log4j via their `System.Logger` bridges).

To troubleshoot native library loading, enable `DEBUG` (`FINE` in `java.util.logging`) for the logger
`io.github.jvoiceproject.piperjni.internal.NativeLibraryLoader`. It then logs the JVM's OS and architecture,
which native library was loaded from where, the ONNX Runtime version it bound to, and the eSpeak NG data directory.
If the ONNX Runtime Java API cannot be used and piper-jni falls back to an ONNX Runtime loaded by other means,
it logs a `WARNING`. With `java.util.logging`, for example:

```properties
handlers=java.util.logging.ConsoleHandler
java.util.logging.ConsoleHandler.level=ALL
io.github.jvoiceproject.piperjni.level=FINE
```

Pass the file with `-Djava.util.logging.config.file=/path/to/logging.properties`.

The native libraries do not log through `System.Logger`:

- **ONNX Runtime** logs to stderr. piper-jni runs its models in the process-wide ONNX Runtime environment,
  which is created by the ONNX Runtime Java API with the default level `WARNING`. To get more detailed logs, create the
  environment with a lower level before piper-jni is loaded, for example
  `OrtEnvironment.getEnvironment(OrtLoggingLevel.ORT_LOGGING_LEVEL_VERBOSE)`. The environment is created only once,
  so this has no effect after it exists.
- **eSpeak NG** and **libpiper** have no runtime debug logging.

## Development

You need to have Java >= 17 and C++ setup.

After cloning the project, you need to init the piper submodule by running:

```shell
git submodule update --init
```

### Build with Docker (Recommended)

You can build for all supported Linux platforms (`amd64`, `arm64`) using Docker:

```shell
./scripts/build_linux-all.sh
```

This uses `docker buildx` to build the native libraries and places them in `src/main/resources/io/github/jvoiceproject/piperjni/native`.

### Native Build (Local)

If you prefer to build locally for your current platform:

- **Linux:** Run `./scripts/build_linux.sh`
- **macOS:** Run `./scripts/build_macos.sh`
- **Windows:** Run `.\scripts\build_win.cmd`

These scripts compile the JNI shared library and copy it directly to the corresponding `src/main/resources/io/github/jvoiceproject/piperjni/native` folder.

### Java Build

Finally, you can build the Java library, run the tests, and package the JAR with Maven:

```shell
./mvnw package
```

Maven will download the Piper voice and configure the unit tests to use it.
Optionally, you can override the voice model name, download URL as well as the text to speak:

```shell
./mvnw \
  -Dtest.model.name="de_DE-thorsten-medium.onnx" \
  -Dtest.model.url="https://huggingface.co/rhasspy/piper-voices/resolve/main/de/de_DE/thorsten/medium" \
  -Dtest.text="Guten Tag!" \
  package
```

### Extending the Native API

If you want to add any missing piper functionality, you need to:

* Add the native method description in [`PiperBinding.java`](src/main/java/io/github/jvoiceproject/piperjni/internal/PiperBinding.java).
* Run the `gen_header.sh` script to regenerate the [`io_github_jvoiceproject_piperjni_internal_PiperBinding.h`](src/main/native/io_github_jvoiceproject_piperjni_internal_PiperBinding.h) header file. 
* Add the native method implementation in [`io_github_jvoiceproject_piperjni_internal_PiperBinding.cpp`](src/main/native/io_github_jvoiceproject_piperjni_internal_PiperBinding.cpp).
* Add a new test for it at [`PiperJNITest.java`](src/test/java/io/github/jvoiceproject/piperjni/PiperJNITest.java).
