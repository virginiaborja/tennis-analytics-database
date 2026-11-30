"""Parse 01_schema.sql into tables / PKs / FKs. Shared by the diagram generator."""
import io, re, os, json

def split_top_level(body):
    out, depth, cur = [], 0, []
    for ch in body:
        if ch == '(':
            depth += 1
        elif ch == ')':
            depth -= 1
        if ch == ',' and depth == 0:
            out.append(''.join(cur)); cur = []
        else:
            cur.append(ch)
    if ''.join(cur).strip():
        out.append(''.join(cur))
    return [s.strip() for s in out if s.strip()]


def parse(path):
    sql = io.open(path, encoding='utf-8').read()
    # strip comments so they can't confuse the parser
    sql = re.sub(r'--[^\n]*', '', sql)
    tables = {}
    order = []
    for m in re.finditer(r'CREATE\s+TABLE\s+(\w+)\s*\((.*?)\n\)\s*ENGINE', sql, re.S | re.I):
        name, body = m.group(1), m.group(2)
        cols, pk, fks, uqs, checks = [], [], [], [], 0
        for item in split_top_level(body):
            flat = ' '.join(item.split())
            if re.match(r'CONSTRAINT\b', flat, re.I):
                mp = re.search(r'PRIMARY\s+KEY\s*\(([^)]*)\)', flat, re.I)
                if mp:
                    pk = [c.strip() for c in mp.group(1).split(',')]
                    continue
                mf = re.search(
                    r'FOREIGN\s+KEY\s*\(([^)]*)\)\s*REFERENCES\s+(\w+)\s*\(([^)]*)\)(.*)$',
                    flat, re.I)
                if mf:
                    fks.append({
                        'col': mf.group(1).strip(),
                        'ref_table': mf.group(2).strip(),
                        'ref_col': mf.group(3).strip(),
                        'cascade': bool(re.search(r'ON\s+DELETE\s+CASCADE', mf.group(4), re.I)),
                    })
                    continue
                mu = re.search(r'UNIQUE\s*\(([^)]*)\)', flat, re.I)
                if mu:
                    uqs.append([c.strip() for c in mu.group(1).split(',')])
                    continue
                if re.search(r'\bCHECK\b', flat, re.I):
                    checks += 1
                    continue
                continue
            # plain column definition
            parts = flat.split(None, 1)
            if not parts:
                continue
            cname = parts[0]
            rest = parts[1] if len(parts) > 1 else ''
            ctype = re.match(r'([A-Za-z]+(?:\s*\([^)]*\))?)', rest)
            ctype = ctype.group(1).replace(' ', '') if ctype else ''
            cols.append({'name': cname, 'type': ctype,
                         'null': not re.search(r'\bNOT\s+NULL\b', rest, re.I)})
        tables[name] = {'name': name, 'cols': cols, 'pk': pk, 'fks': fks,
                        'uniques': uqs, 'checks': checks}
        order.append(name)
    return tables, order
