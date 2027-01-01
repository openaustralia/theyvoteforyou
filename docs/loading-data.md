# Loading data

## Australia

These rake tasks are the ones you're most likely to need to run. You
can run them as the `deploy` user in `/srv/www/production/current`, for instance:

```
deploy@ip-172-31-37-36:/srv/www/production/current$ RAILS_ENV=production bundle exec rake application:load:divisions[2018-10-18]
```

* `application:load:members` loads members, offices and electorates. You always
need this to run the site. Strictly speaking it only needs to run when details
need updating but can be run as often as you like as it only updates data.
* `application:load:divisions[from_date,to_date]` load division[s]. `to_date` is
optional and if omitted, allows you to load a single date.
* `application:cache` this namespace contains cache updating tasks that are
necessary for the site to run. They should be self-explanatory.
* `application:portraits:mirror` downloads MP portraits into `public/system/portraits/`
so the site serves them itself. Run it once after first setting up, then the nightly
cron keeps it current.

Daily updates are carried out by the `application:load:daily` Rake task,
which is run daily at 09:15 by cron. It reloads members, then loads published Hansard
days missing from the database, and any day still marked proof or unknown. `DRY_RUN=1` only logs.
Portraits and social media cards are refreshed by `application:cron:nightly`, run at 02:05.

## Popolo

Countries that use [Popolo](http://www.popoloproject.com/), e.g. Ukraine, only need to know about the `application:load:popolo` Rake task. It will load people or country data, depending on what it finds in the file.
