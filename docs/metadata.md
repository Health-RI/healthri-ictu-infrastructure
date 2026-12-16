# Adding, updating and deleting metadata

This guide is for the people who manage catalogue content in a Piveau installation deployed from this repository, such as the Health-RI HealthData@EU installation and the HDAB-NL one. They add, update and delete HealthDCAT-AP metadata through the hub-repo API with `scripts/metadata.sh`.

The portal (hub-ui) can't do this yet. Its editor needs a login service, and this stack doesn't include one. Editing in a front end is a follow-up.

## What you need

- A shell with `bash` and `curl` (Linux, macOS, or WSL on Windows) and a checkout of this repository.
- Network access to hub-repo on the host, on port `9080`. If the port isn't reachable from your machine, open an SSH tunnel and keep it open:

  ```bash
  ssh -N -L 9080:localhost:9080 <user>@<host>
  ```

- The hub-repo API key. It is `PIVEAU_HUB_API_KEY` in `config/hub-repo/conf/config.json`. Ask the stack owner for the key of each installation, and don't paste it into tickets or chat.

Set both once per shell:

```bash
export HUB_REPO_URL=http://localhost:9080      # or the host's address
export HUB_REPO_API_KEY='<the API key>'
```

## How the metadata is organised

- Every dataset belongs to a **catalogue**, so create the catalogue first. A catalogue id contains only lowercase letters, digits and `-`, for example `hdab-nl`.
- You name each dataset with an id of your choice, its **original id**, such as the dataset's own identifier at the data holder. It contains only lowercase letters, digits, `-` and `~`. Together with the catalogue, this id addresses the dataset for every later update or delete. Keep a list of the ids you use; `dataset list` prints them too.
- hub-repo gives every resource its own URI, so the subject URIs in your file may be anything, including the ones the HealthData@EU description assistant writes.
- A `put` **replaces** the whole record with the contents of your file. It doesn't merge. To change one field, get the current record, edit it, and put it back.

## Adding a catalogue

Start from [`examples/catalogue.ttl`](examples/catalogue.ttl) and change the title, description and publisher:

```bash
scripts/metadata.sh catalogue put hdab-nl docs/examples/catalogue.ttl
```

`HTTP 201` means hub-repo created the catalogue; `HTTP 204` means it updated an existing one.

## Adding or updating a dataset

1. Describe the dataset in the HealthData@EU description assistant or another HealthDCAT-AP tool, and download the RDF. Turtle (`.ttl`), RDF/XML (`.rdf`) and JSON-LD (`.jsonld`) all work; the script reads the format from the file extension.
2. Upload it with an id of your choice:

   ```bash
   scripts/metadata.sh dataset put hdab-nl my-dataset-id ~/Downloads/dataset.ttl
   ```

   | Result | Meaning |
   | --- | --- |
   | `HTTP 201` | created |
   | `HTTP 204` | updated |
   | `HTTP 304` | the file matches what is stored, so nothing changed |
   | `HTTP 400` | hub-repo couldn't read the file, for example a syntax error; the response says where |
   | `HTTP 404` | the catalogue doesn't exist |

3. Check the result in the portal, or print the stored record:

   ```bash
   scripts/metadata.sh dataset get hdab-nl my-dataset-id
   ```

To update the dataset, run the same `put` with the same catalogue and id and the new file.

### Check your metadata before you upload it

hub-repo stores any well-formed RDF, **including datasets that aren't valid HealthDCAT-AP**: in a test it accepted a dataset without a title or description. Make sure the file is complete before you upload it, for example by finishing all required fields in the description assistant or by checking the file against the HealthDCAT-AP SHACL shapes of the release you target (Release 8, or Release 9 once it's out).

The HealthDCAT-AP profile in `config/hub-repo/profiles/healthdcatap/` decides how hub-repo and the portal handle the HealthDCAT-AP properties. Moving to Release 9 may need an update of those files and of the hub-repo image.

## Deleting

Deleting can't be undone. The script asks for confirmation; pass `--yes` to skip the question, for example in a script.

```bash
scripts/metadata.sh dataset delete hdab-nl my-dataset-id      # one dataset, with its distributions
scripts/metadata.sh catalogue delete hdab-nl                   # the catalogue AND every dataset in it
```

## Listing what is there

```bash
scripts/metadata.sh catalogue list
scripts/metadata.sh dataset list hdab-nl
```

hub-repo sends every change to the search index (hub-search) itself, so the portal shows it without any further step.

## Without the script

The script is a thin wrapper around the hub-repo API, so `curl` or any HTTP client works too. Send the API key in the `X-API-Key` header and the RDF format in `Content-Type`:

| Action | Request |
| --- | --- |
| Create or replace a catalogue | `PUT /catalogues/{catalogueId}` |
| Delete a catalogue | `DELETE /catalogues/{catalogueId}` |
| Create a dataset | `PUT /datasets/{id}?catalogue={catalogueId}` |
| Replace a dataset | `PUT /catalogues/{catalogueId}/datasets/origin?originalId={id}` |
| Read a dataset | `GET /catalogues/{catalogueId}/datasets/origin?originalId={id}` |
| Delete a dataset | `DELETE /catalogues/{catalogueId}/datasets/origin?originalId={id}` |
| Update or delete a dataset by its `dct:identifier` | `PUT` / `DELETE /catalogues/{catalogueId}/datasets/by-dct-identifier?dctIdentifier={identifier}` |

The OpenAPI description says the `origin` route also creates datasets. The hub-repo image in `docker-compose.yml` (`sha-3169de4`) answers `404 Dataset not found` for a dataset that doesn't exist yet, though, so `scripts/metadata.sh` creates through `PUT /datasets/{id}?catalogue=…` and updates through the `origin` route. The full API description is the OpenAPI file inside the hub-repo image (`webroot/openapi.yaml` in the jar).

```bash
curl -X PUT -H "X-API-Key: $HUB_REPO_API_KEY" -H "Content-Type: text/turtle" \
  --data-binary @dataset.ttl \
  "$HUB_REPO_URL/datasets/my-dataset-id?catalogue=hdab-nl"
```
