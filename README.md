# Kramerius Docker Compose

Tento repozitář obsahuje Docker Compose konfiguraci pro spuštění služeb Krameria.

Spouštěné služby:
 - Eduid keycloak
 - IIP server
 - Solr verze 9.X
 - Jádro krameria
 - Pomocné databáze postgres 18 (pro jádro, procesy a keycloak), upgrade stávající instalace viz [MIGRACE-POSTGRES-18.md](MIGRACE-POSTGRES-18.md)

## Proměnné prostředí v `.env`

Soubor `.env` nastavuje verze image a runtime hodnoty používané službami Docker Compose. Proměnné pro přípravu core a kolekcí Solru jsou oddělené a jsou uvedené na začátku `scripts/solr_setup.sh`.

| Proměnná | Použití |
| --- | --- |
| `CORE_VERSION` | Verze image jádra a workerů Krameria včetně CDK workeru. |
| `PROCESS_MANAGER_VERSION` | Verze image Process Manageru. |
| `WEB_CLIENT_VERSION` | Verze image webového klienta. |
| `ADMIN_CLIENT_VERSION` | Verze image administračního klienta. |
| `HTTPD_PROXY_VERSION` | Verze image HTTP proxy. |
| `KRAMERIUS_POSTGRES_VERSION` | Verze PostgreSQL image pro databázi Krameria a Process Manageru. |
| `KEYCLOAK_POSTGRES_VERSION` | Verze PostgreSQL image pro Keycloak. |
| `IMAGE_SERVER_DOMAIN`, `AUDIO_SERVER_DOMAIN` | Doménové aliasy imageserveru a audioserveru v Compose síti. |
| `WEB_CLIENT_DOMAIN`, `ADMIN_CLIENT_DOMAIN`, `KEYCLOAK_DOMAIN` | Domény klientů a Keycloaku použité službami a proxy. |
| `KRAMERIUS_JAVA_OPTS` | Dodatečné parametry JVM pro jádro Krameria. |
| `SOLR_JAVA_MEM` | Počáteční a maximální paměť JVM Solru. |

Po změně verzí, domén nebo paměťových limitů uprav `.env` a znovu vytvoř příslušné kontejnery.

## Nutné instalační kroky
 1. Zkontrolovat či nahradit aktuální verzi jádra v `docker compose` https://github.com/ceskaexpedice/kramerius-docker-compose/blob/main/docker-compose.yml#L5
 2. Pozměnit doménu pro keycloak v docker compose [zde](https://github.com/ceskaexpedice/kramerius-docker-compose/blob/main/docker-compose.yml#L144-L145)
 3. V horní části `scripts/solr_setup.sh` nastavit profil (`single`, `cloud` nebo `cdk`) a verzi instalačního balíčku; po startu odpovídajícího Compose deploymentu skript stáhne `installation.zip` z příslušného [release](https://github.com/ceskaexpedice/kramerius/releases) a připraví vybraná core nebo kolekce.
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

### Příprava Solr core a kolekcí

Po spuštění odpovídajícího deploymentu spusť:

```bash
bash scripts/solr_setup.sh
```

Skript stáhne instalační ZIP podle `INSTALLATION_VERSION`. Profil `INSTALLATION_TYPE` vybírá `single`, `cloud` nebo `cdk`; musí odpovídat spuštěnému Solr deploymentu. Tyto hodnoty, endpoint Solru, datový adresář a výchozí počty shardů a replik jsou definované na začátku skriptu odděleně od `.env`.

Pro `single` a `cloud` skript nabídne konfigurace `kapp-sync`, `logs`, `monitor`, `processing`, `sdnnt-sync` a `search`. Pro `cdk` nabídne `search`, `updates` a `reharvest`. Enter použije výchozí název, `-` danou konfiguraci přeskočí a vlastní název, například `search_v1`, vytvoří novou variantu. Skript před změnami ověří, že všechny vybrané konfigurace v ZIPu existují.

Cílový Solr endpoint je ve skriptu nastavený na `http://127.0.0.1:8983/solr`. SolrCloud konfigurace se nahrává přes Solr API a kolekce se vytváří přes Collections API. Pro každou cloud/CDK kolekci se zvlášť zadá počet shardů a replik; Enter potvrdí výchozí hodnotu. `search` má výchozí 3 shardy, ostatní kolekce 1 shard a výchozí počet replik je 1. Například po zadání názvu `search_v1` se zobrazí:

```text
Počet shardů pro 'search_v1' [3]:
Počet replik pro 'search_v1' [1]:
```

U standalone Solru se shardování neřeší a skript tyto otázky nepokládá. Existující core, kolekce ani configset skript nepřepisuje. Vytvoření kolekce samo neprovádí reindexaci ani přepnutí konfigurace Krameria.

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

    
