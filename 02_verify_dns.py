import dns.exception
import dns.resolver

from lab1_env import domains


DOMAINS = domains()


def query_dns(domain, record_type):

    print(
        f"\n{domain} "
        f"{record_type} records"
    )

    print("-" * 60)

    try:

        answers = dns.resolver.resolve(
            domain,
            record_type,
        )

        for answer in answers:
            print(answer)

        return True

    except dns.resolver.NoAnswer:

        print(
            f"No {record_type} records published "
            f"at this DNS label."
        )

        return True

    except dns.resolver.NXDOMAIN:

        print(
            f"DOMAIN NOT FOUND: {domain}"
        )

        return False

    except dns.resolver.NoNameservers:

        print(
            f"No responding nameservers "
            f"for {domain}."
        )

        return False

    except dns.exception.Timeout:

        print(
            f"DNS query timed out "
            f"for {domain}."
        )

        return False

    except Exception as error:

        print(
            f"DNS QUERY FAILED: "
            f"{error}"
        )

        return False


print("=" * 70)
print("PUBLIC DNS VERIFICATION")
print("=" * 70)

for domain in DOMAINS:

    query_dns(
        domain,
        "NS",
    )

    query_dns(
        domain,
        "TXT",
    )
