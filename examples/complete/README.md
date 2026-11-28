# Example: complete

See the module README for the inputs. Credentials come from `SCW_ACCESS_KEY`, `SCW_SECRET_KEY` and `SCW_DEFAULT_PROJECT_ID`; apply with `tofu init && tofu apply`.

Creates a Private Network, a Secret Manager secret (write-only payload), a container, a function from `function/handler.py`, a job with a Secret Manager reference, and the crons and triggers. Everything is named `tfmod-serverless-it-complete` and tagged `purpose=module-test`; run `tofu destroy` afterwards. SQS/NATS triggers and custom domains are not part of it (they need a Messaging and Queuing account and a DNS zone): the unit tests cover them.
