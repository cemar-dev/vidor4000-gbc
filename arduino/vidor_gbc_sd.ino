
#include <SPI.h>
#include <SD.h>

// Arduino MKR MEM Shield
#define SD_CS_PIN 4

// File FPGA
#define FPGA_FILE "/vidor_gbc.rbf"

File fpgaFile;

void setup() {
  Serial.begin(115200);

  unsigned long start = millis();

  while (!Serial && millis() - start < 5000) {
    // Attesa monitor seriale
  }

  Serial.println();
  Serial.println("==============================");
  Serial.println(" VIDOR GBC - SD CARD MANAGER");
  Serial.println("==============================");

  // Inizializza SD
  Serial.println("Inizializzazione microSD...");

  if (!SD.begin(SD_CS_PIN)) {
    Serial.println("ERRORE: microSD non rilevata!");
    return;
  }

  Serial.println("microSD OK!");

  // Cerca il bitstream
  Serial.println("Ricerca vidor_gbc.rbf...");

  if (!SD.exists(FPGA_FILE)) {
    Serial.println("ERRORE: vidor_gbc.rbf non trovato!");
    Serial.println("Inserire il file nella root della SD.");
    return;
  }

  fpgaFile = SD.open(FPGA_FILE, FILE_READ);

  if (!fpgaFile) {
    Serial.println("ERRORE: impossibile aprire il file!");
    return;
  }

  unsigned long fileSize = fpgaFile.size();

  Serial.println("Bitstream trovato!");
  Serial.print("Dimensione: ");
  Serial.print(fileSize);
  Serial.println(" byte");

  // Lettura a blocchi senza occupare tutta la RAM
  const size_t BUFFER_SIZE = 512;
  uint8_t buffer[BUFFER_SIZE];

  unsigned long totalRead = 0;
  uint32_t checksum = 0;

  Serial.println("Verifica lettura file...");

  while (fpgaFile.available()) {
    int bytesRead = fpgaFile.read(buffer, BUFFER_SIZE);

    if (bytesRead <= 0) {
      Serial.println("ERRORE durante la lettura!");
      fpgaFile.close();
      return;
    }

    for (int i = 0; i < bytesRead; i++) {
      checksum += buffer[i];
    }

    totalRead += bytesRead;
  }

  fpgaFile.close();

  Serial.println("------------------------------");
  Serial.println("LETTURA COMPLETATA");
  Serial.print("Byte letti: ");
  Serial.println(totalRead);

  Serial.print("Checksum: 0x");
  Serial.println(checksum, HEX);

  if (totalRead == fileSize) {
    Serial.println("VERIFICA SD: OK");
  } else {
    Serial.println("VERIFICA SD: ERRORE");
  }

  Serial.println("------------------------------");
  Serial.println("FPGA NON ANCORA CONFIGURATA");
  Serial.println("In attesa del loader Vidor.");
}

void loop() {
  delay(1000);
}
