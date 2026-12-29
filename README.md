# Kramerius Docker Compose

Tento repozitář obsahuje Docker Compose konfiguraci pro spuštění služeb Krameria.

Spouštěné služby:
 - Eduid keycloak
 - IIP server
 - Solr verze 9.X
 - Jádro krameria
 - Pomocné databáze postgres 18 (pro jádro, procesy a keycloak), upgrade stávající instalace viz [MIGRACE-POSTGRES-18.md](MIGRACE-POSTGRES-18.md)

## Nutné instalační kroky
 1. Zkontrolovat či nahradit aktuální verzi jádra v `docker compose` https://github.com/ceskaexpedice/kramerius-docker-compose/blob/main/docker-compose.yml#L5
 2. Pozměnit doménu pro keycloak v docker compose [zde](https://github.com/ceskaexpedice/kramerius-docker-compose/blob/main/docker-compose.yml#L144-L145)
 3. Synchornizovat [jádra](https://github.com/ceskaexpedice/kramerius-docker-compose/tree/main/mnt/containers/solr/data) s patřičným balíčkem `instalation.zip`, který je připojen ke každému [releasu](https://github.com/ceskaexpedice/kramerius/releases). Adresář se jmenuje **solr-9.x**
 4. Upravit konfiguraci dle aktuálního stavu v souboru `configuration.properties`:
     - https://github.com/ceskaexpedice/kramerius-docker-compose/blob/main/mnt/import/.kramerius4/configuration.properties#L22 - Adresa klientské aplikace
     - https://github.com/ceskaexpedice/kramerius-docker-compose/blob/main/mnt/import/.kramerius4/configuration.properties#L16 - Cesta k api serveru
 5. Upravit konfiguraci dle aktuálního stavu v souboru `migration.properties`:
     - https://github.com/ceskaexpedice/kramerius-docker-compose/blob/main/mnt/import/.kramerius4/migration.properties#L4 - Domena imageserveru
     - https://github.com/ceskaexpedice/kramerius-docker-compose/blob/main/mnt/import/.kramerius4/migration.properties#L5 - Domena imageserveru
     - https://github.com/ceskaexpedice/kramerius-docker-compose/blob/main/mnt/import/.kramerius4/migration.properties#L15 - Domena audioserveru
 6. Do adresáře pro [keycloak theme](https://github.com/ceskaexpedice/kramerius-docker-compose/tree/main/mnt/containers/eduid/providers) nahrát téma z [tohoto projektu](https://github.com/ceskaexpedice/keycloak-kramerius-theme/releases/tag/7.0.32) a postupovat dle [tohoto návodu](https://github.com/ceskaexpedice/keycloak-kramerius-theme?tab=readme-ov-file#keycloak-theme-kramerius).
 7. Pozměnit [keycloak.json](https://github.com/ceskaexpedice/kramerius-docker-compose/blob/main/mnt/import/.kramerius4/keycloak.json#L3). 


## Varianty deploymentu přes Docker Compose override

Základní konfigurace v `docker-compose.yml` spouští standardní deployment Krameria se samostatným Solrem. Další varianty se přidávají pomocí override souborů, takže společné služby není potřeba udržovat ve více kopiích.

### Standardní deployment se samostatným Solrem

```bash
docker compose up -d
```

### Standardní deployment se SolrCloudem

```bash
docker compose -f docker-compose.yml -f docker-compose.solrcloud.yml up -d
```

Tato varianta spouští tři uzly SolrCloudu (`solr`, `solr2`, `solr3`) a ZooKeeper. Kramerius komunikuje se službou `solr` na portu 8983; v SolrCloudu jde o první uzel.

### CDK deployment se SolrCloudem

```bash
docker compose -f docker-compose.yml -f docker-compose.solrcloud.yml -f docker-compose.cdk.yml up -d
```

Tato varianta přidá CDK worker ke stejnému jádru a ostatním službám. Verze image CDK workeru se bere z `CORE_VERSION` v `.env`.

Spouštěj vždy jednu variantu pod stejným názvem Compose projektu. Pokud mají varianty běžet současně, je potřeba oddělit názvy projektů, datové adresáře a host porty. Výslednou konfiguraci lze zkontrolovat příkazem `docker compose -f docker-compose.yml -f docker-compose.solrcloud.yml config`; pro CDK přidej také `-f docker-compose.cdk.yml`.

## Chráněný kanál
Chráněný kanál se již nepoužívá ve formě samostatného docker image.  Nyní je realizován API klíč.


## Synchronizace se SDNNT  NKP

1. spustit command `crontab -e` a doplnit nasledujici radky:
```   
   # NKP Logs
   0 3 * * * /data/kramerius/cronscripts/generateLogs.sh
   
   # SDNNT sync
   0 21 * * 1,3,5 /data/kramerius/cronscripts/sdnnt_sync.sh

   # SDNNT apply
   0 23 * * 1,3,5 /data/kramerius/cronscripts/sdnnt_apply.sh
```

    
