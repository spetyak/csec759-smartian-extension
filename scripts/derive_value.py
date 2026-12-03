import sys

def parse_for_CVE_total(plotfile):

    f = open(plotfile, "r")
    for line in f:
        if line.startswith("60m"):
            _, CVEs_str = line.split(" ")
            num_CVEs = float(CVEs_str)
    f.close()

    return num_CVEs

def calculate_percentage_increase(comp_num, base_num):
    if base_num == 0:
        return comp_num * 100
    else:
        return ((comp_num - base_num) / (base_num)) * 100



def main():

    dfa_plotfile = sys.argv[1]
    nodfa_plotfile = sys.argv[2]

    dfa_CVE_count = parse_for_CVE_total(dfa_plotfile)
    nodfa_CVE_count = parse_for_CVE_total(nodfa_plotfile)

    print(f"CVE count w/ data-flow analysis for 2 contracts: {dfa_CVE_count}")
    print(f"CVE count w/ no analysis for 2 contracts:        {nodfa_CVE_count}")

    percent_CVE_count_increase = calculate_percentage_increase(dfa_CVE_count, nodfa_CVE_count)

    print(f"Percentage increase in CVE count using SMARTIAN dfa: {percent_CVE_count_increase:.2f}%")

if __name__ == "__main__":
    main()
