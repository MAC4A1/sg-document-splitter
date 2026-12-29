# sg-document-splitter

A Mule 4 application for Salvo Grima. It takes scanned PDFs from a folder, reads each page with MuleSoft IDP, and saves one PDF per sales order together with a stamp and signature report.

## How it works

1. A file listener watches `<idp.dir>/incoming`, including subfolders.
2. Each PDF is split into single pages (`PdfPages.java`, using PDFBox).
3. Pages are sent to the IDP document action in parallel. The app polls until each result is ready.
4. Consecutive pages with the same sales order number are joined into one PDF.
5. Results are written to `<idp.dir>/output/<folder>/<document name>/`.
6. The source file moves to `<idp.dir>/processed`, or to `<idp.dir>/failed` if any step fails.

Files that are not PDFs are logged and moved to `processed`.

## Requirements

- Anypoint Studio with Mule runtime 4.13
- Java 17 and Maven
- Anypoint Exchange credentials in `~/.m2/settings.xml`, under the server id `anypoint-exchange-v3`
- A connected app with permission to execute published IDP actions

## Setup

```bash
cp src/main/resources/secrets.properties.example src/main/resources/secrets.properties
```

Fill in the client ID and secret. Then set `idp.dir` in `src/main/mule/sg-idp-document-processing.xml` to a folder on your machine, or pass `-M-Didp.dir=/your/folder` to the runtime.

Create an `incoming` folder inside it.

## Run

In Anypoint Studio, import the project and run it as a Mule application. To build from the command line:

```bash
mvn clean package
```

The built JAR contains `secrets.properties`, so do not share it.

## Configuration

Settings are in `src/main/resources/config.properties`.

| Property | Meaning |
| --- | --- |
| `idp.host`, `idp.port` | IDP runtime host (EU) |
| `idp.tokenUrl` | OAuth token endpoint |
| `idp.apiVersion` | API version in the request path |
| `idp.organizationId`, `idp.actionId` | Which document action to call |
| `idp.actionVersion` | Change this when a new action version is published |
| `idp.pollIntervalMillis`, `idp.pollMaxRetries` | How long to wait for a result |
| `idp.maxConcurrency` | Pages processed at the same time |

The API specification for the action is in `assets/idp/`.

## Output

| File | Contents |
| --- | --- |
| `SOR00000000.pdf` | All pages of one sales order |
| `SOR00000000_p1-3.pdf` | Used when the same number appears in two separate places |
| `UNKNOWN-page-N.pdf` | A page whose sales order number could not be read |
| `report.csv` | One row per page: sales order, file name, page, stamp, signature |

## Notes

- Every page is one IDP execution and uses Automation Credits. Test with small files.
- Pages that IDP marks `MANUAL_VALIDATION_REQUIRED` are currently treated as successful. Their values are not reviewed.
- If one page fails, the whole file goes to `failed`, and running it again sends every page again.
- SharePoint intake is not wired in yet. The local folder stands in for it.

## Folder layout

| Folder | Contents |
| --- | --- |
| `src/` | Mule flows, Java helper and settings |
| `exchange-docs/` | Anypoint Exchange documentation page |
| `assets/idp/` | IDP API specification |
| `assets/samples/` | Sample PDFs |
| `assets/scripts/` | Command line tools |
| `assets/certs/` | SharePoint certificate and keystore (ignored by git) |
| `assets/output/` | Script output (ignored by git) |
| `assets/local/` | Personal notes and scratch files (ignored by git) |

## Command line script

`assets/scripts/idp-run.sh` sends a single file to IDP without Mule. It needs `curl`, `jq`, `pdfseparate` and `pdfunite`, and reads `CLIENT_ID` and `CLIENT_SECRET` from `.env`. It calls action version 1.0.0, while the Mule app uses the version in `config.properties`.

```bash
assets/scripts/idp-run.sh "assets/samples/Internal Docs.pdf"
```
