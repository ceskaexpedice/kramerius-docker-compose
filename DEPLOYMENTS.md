# Varianty deploymentu

`docker-compose.yml` zůstává výchozím deploymentem: všechny běžné služby Krameria a jeden samostatný Solr. Další varianty se přidávají přes Compose override soubory.

## Standardní Kramerius se samostatným Solrem

```bash
docker compose up -d
```

## Standardní Kramerius se SolrCloudem

```bash
docker compose -f docker-compose.yml -f docker-compose.solrcloud.yml up -d
```

V tomto režimu jsou služby `solr`, `solr2` a `solr3` tři uzly SolrCloudu. Služba `zookeeper` zajišťuje koordinaci. Kramerius nadále používá adresu `solr:8983`; Docker Compose ji nasměruje na první uzel.

## CDK se SolrCloudem

```bash
docker compose -f docker-compose.yml -f docker-compose.solrcloud.yml -f docker-compose.cdk.yml up -d
```

Tento režim přidá službu `cdkWorker` ke stejnému jádru, ostatním službám a SolrCloudu.

## Kontrola výsledné konfigurace

```bash
docker compose config
docker compose -f docker-compose.yml -f docker-compose.solrcloud.yml config
docker compose -f docker-compose.yml -f docker-compose.solrcloud.yml -f docker-compose.cdk.yml config
```

Spouštěj vždy jen jednu variantu pod stejným názvem projektu. Pokud mají deploymenty běžet souběžně, potřebují oddělené názvy projektů, datové adresáře a host porty. Tři Solr uzly na jednom hostiteli samy o sobě nezajišťují odolnost proti výpadku hostitele.

CDK worker používá `${CORE_VERSION}` ze souboru `.env`, stejně jako ostatní části stacku, které sdílejí verzi jádra.
