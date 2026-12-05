# Admin panel and feature flags

## Accessing the admin panel

The administration panel, which currently doesn't do a whole lot, can be accessed in development at http://localhost:3000/admin/ and in production at https://theyvoteforyou.org.au/admin. You must be an admin to be able to access that page. Any user that is an admin can make another user and admin too using the admin panel. The first admin user must be created via the rails console:
```
deploy@hostname:/srv/www/production/current$ RAILS_ENV=production bundle exec rails c
Loading production environment (Rails 8.0.2)
3.4.4 :001 >  User.find_by(email: "person@example.com")
 => #<User id: 123, created_at: "2021-05-03 10:26:02.000000000 +1000", updated_at: "2025-05-09 10:21:17.000000000 +1000", api_key: "[FILTERED]", admin: true, staff: true, name: "person", email: "person@example.com">
3.4.4 :002 >$ bundle exec rails c
irb> User.find_by(email: "person@example.com").update(admin: true)
```

Obviously substitute the email address in the command above.

### Announcements

Admins can publish a bar across the top of every page at `/admin/announcements`. The body is HTML, and only links, bold, italic, line breaks and paragraphs are kept. An announcement shows when it is published and the current time is between its optional start and end. If more than one is live, only the one that started most recently shows, and one with no start counts from when it was created. Times are in Sydney time. The announcement is part of the page HTML, so it relies on pages not being cached by a shared cache such as Cloudflare. They are sent as private today, and a spec fails if that changes.

## Feature flags

Some features that are still in development are enabled via "feature flags". The features can optionally switched on for certain users, block of users or everyone. These flags are administered at https://theyvoteforyou.org.au/admin/flipper/features in production or http://localhost:3000/admin/flipper/features when in development.

The names of the features added in the admin panel need to match those in the code at `config/initializers/flipper.rb`.

To enable a feature for a particular user: Go to the feature on the flipper admin panel. Then click the button "Add an actor". Then add the `flipper_id` which for a user will be of the form `User;<user id>`. So for example it could be `User;3`.
