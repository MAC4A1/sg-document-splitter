# sg-document-splitter

A Mule 4 application for Salvo Grima. It takes scanned PDFs from a SharePoint library, reads each page with MuleSoft IDP, and saves one PDF per sales order, sorted by whether it is stamped and signed.

## For users

Drop PDFs, or a folder of PDFs, into `Incoming`. The application checks every 30 seconds.

| Folder | Contents |
| --- | --- |
| `Incoming` | Put files here |
| `Processing` | Files being worked on |
| `Results/<name (date time)>/Passed` | Orders with a stamp and signature on every page |
| `Results/<name (date time)>/Failed` | Orders with a page that has no stamp or no signature |
| `Results/<name (date time)>/Review` | Orders a person has to check |
| `Results/<name (date time)>/report.csv` | One row per page, with what was found |
| `Originals` | The source files, once processed |
| `Errors` | Files that could not be processed, each with a note saying why |

For an order in `Review`, open it, check the pages named in the report, and move it to `Passed` or `Failed`.

Every upload gets its own timestamp, so uploading the same file twice never overwrites anything. It is processed again and charged again. A `%` in a file name is replaced by `_`.

## How an order is sorted

1. `Failed` if any page that IDP is sure about lacks a stamp or a signature.
2. Otherwise `Review` if any page needs manual validation, could not be read, or the sales order number is unreadable.
3. Otherwise `Passed`.

Consecutive pages with the same sales order number form one order. If no page of a file can be read, the file goes to `Errors`.

## Requirements

- Anypoint Studio with Mule runtime 4.13
- Java 17 and Maven
- Anypoint Exchange credentials in `~/.m2/settings.xml`, under the server id `anypoint-exchange-v3`
- A connected app with permission to execute published IDP actions

## Setup

```bash
cp src/main/resources/secrets.properties.example src/main/resources/secrets.properties
```

Fill in the IDP client ID and secret and the SharePoint app secret. The SharePoint app needs Microsoft Graph permission to read and write the site in `sharepoint.siteId`. Missing folders are created in the root of the Documents library.

Run only one instance of the application.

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
| `idp.protocol`, `idp.host`, `idp.port` | IDP runtime (EU) |
| `idp.tokenUrl` | OAuth token endpoint |
| `idp.apiVersion` | API version in the request path |
| `idp.organizationId`, `idp.actionId` | Which document action to call |
| `idp.actionVersion` | Change this when a new action version is published |
| `idp.pollIntervalMillis`, `idp.pollMaxRetries` | How long to wait for a result |
| `idp.maxConcurrency` | Pages processed at the same time |
| `sharepoint.clientId`, `sharepoint.tokenUrl`, `sharepoint.siteId` | SharePoint app and site |
| `sharepoint.pollSeconds` | How often `Incoming` is checked |
| `sharepoint.maxConcurrency` | Parallel SharePoint calls |
| `sharepoint.folder.*` | Folder names |
| `graph.retries`, `graph.retryMillis` | Retries of SharePoint calls |
| `http.timeoutMillis` | Response timeout |
| `app.timezone` | Time zone of the timestamps |

The API specification for the action is in `assets/idp/`.

## File names

| File | Contents |
| --- | --- |
| `SOR00000000.pdf` | All pages of one sales order |
| `SOR00000000_p1-3.pdf` | Used when the same number appears in two separate places |
| `UNKNOWN-page-N.pdf` | A page whose sales order number could not be read |

## Logs and troubleshooting

The log is `logs/sg-idp-document-processing.log` in the Mule runtime. Lines from the application have the category `com.salvogrima.intake` and name the run, the page and the IDP execution ID.

- `Upload Error` lines give the reason a file went to `Errors`. The same reason is in the note next to the file.
- A file found in `Processing` at the start of a check was interrupted by a restart. It is moved to `Errors` and is not run again automatically, to avoid paying twice. To retry, move it back to `Incoming`.

## Notes

- Every page is one IDP execution and uses Automation Credits. Test with small files.
- Subfolders of `Incoming` are read one level deep.
- A retention policy on the library stops folders that still contain files from being deleted.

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
