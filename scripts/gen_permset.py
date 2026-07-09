#!/usr/bin/env python3
"""Regenerates Loan_Origination_Admin permission set with full access to every custom
object, permissionable field, Apex class, VF page, and existing tabs. FLS rules:
- master-detail / required / autonumber fields are skipped (not permissionable)
- formula / rollup fields are read-only (editable=false)
- __mdt and __e objects are excluded from object/field permissions
"""
import os, re, glob

BASE = os.path.join(os.path.dirname(__file__), '..', 'force-app', 'main', 'default')
BASE = os.path.abspath(BASE)
PS = os.path.join(BASE, 'permissionsets', 'Loan_Origination_Admin.permissionset-meta.xml')

def field_blocks(xml):
    return re.findall(r'<fields>.*?</fields>', xml, re.S)

def tag(block, name):
    m = re.search(r'<%s>([^<]*)</%s>' % (name, name), block)
    return m.group(1) if m else None

obj_perms = {}   # object -> full
field_perms = {} # object.field -> editable bool

STANDARD_WITH_CUSTOM = {'Case'}

for obj_dir in sorted(glob.glob(os.path.join(BASE, 'objects', '*'))):
    obj = os.path.basename(obj_dir)
    is_custom = obj.endswith('__c')
    is_mdt = obj.endswith('__mdt')
    is_event = obj.endswith('__e')
    if is_mdt or is_event:
        continue
    if is_custom:
        obj_perms[obj] = True
    elif obj in STANDARD_WITH_CUSTOM:
        obj_perms[obj] = True

    # gather fields from inline object file + separate field files
    field_xmls = []
    main_file = os.path.join(obj_dir, obj + '.object-meta.xml')
    if os.path.exists(main_file):
        field_xmls += field_blocks(open(main_file, encoding='utf-8').read())
    for ff in glob.glob(os.path.join(obj_dir, 'fields', '*.field-meta.xml')):
        field_xmls.append(open(ff, encoding='utf-8').read())

    for fb in field_xmls:
        fname = tag(fb, 'fullName')
        if not fname or not fname.endswith('__c'):
            continue
        ftype = tag(fb, 'type')
        required = (tag(fb, 'required') == 'true')
        is_formula = '<formula>' in fb
        if ftype in ('MasterDetail', 'AutoNumber', 'Summary'):
            continue
        if required:
            continue
        editable = not is_formula
        field_perms['%s.%s' % (obj, fname)] = editable

# Record types (object.developerName) - both separate files and inline in object xml
record_types = []
for obj_dir in sorted(glob.glob(os.path.join(BASE, 'objects', '*'))):
    obj = os.path.basename(obj_dir)
    for rt in sorted(glob.glob(os.path.join(obj_dir, 'recordTypes', '*.recordType-meta.xml'))):
        dev = os.path.basename(rt).split('.recordType-meta.xml')[0]
        record_types.append('%s.%s' % (obj, dev))
    main_file = os.path.join(obj_dir, obj + '.object-meta.xml')
    if os.path.exists(main_file):
        txt = open(main_file, encoding='utf-8').read()
        for block in re.findall(r'<recordTypes>.*?</recordTypes>', txt, re.S):
            fn = tag(block, 'fullName')
            if fn:
                key = '%s.%s' % (obj, fn)
                if key not in record_types:
                    record_types.append(key)
record_types = sorted(set(record_types))

# Apex classes
classes = sorted(os.path.basename(f)[:-4] for f in glob.glob(os.path.join(BASE, 'classes', '*.cls')))
# VF pages
pages = sorted(os.path.basename(f)[:-5] for f in glob.glob(os.path.join(BASE, 'pages', '*.page')))
# Tabs (existing tab metadata)
tabs = sorted(os.path.basename(f).split('.tab-meta.xml')[0] for f in glob.glob(os.path.join(BASE, 'tabs', '*.tab-meta.xml')))

out = []
out.append('<?xml version="1.0" encoding="UTF-8"?>')
out.append('<PermissionSet xmlns="http://soap.sforce.com/2006/04/metadata">')
out.append('    <label>Loan Origination Admin</label>')
out.append('    <description>Full access to all Loan Origination System objects, fields, tabs, Apex, and pages.</description>')
out.append('    <hasActivationRequired>false</hasActivationRequired>')

for obj in sorted(obj_perms):
    out += ['    <objectPermissions>',
            '        <allowCreate>true</allowCreate>',
            '        <allowDelete>true</allowDelete>',
            '        <allowEdit>true</allowEdit>',
            '        <allowRead>true</allowRead>',
            '        <modifyAllRecords>true</modifyAllRecords>',
            '        <object>%s</object>' % obj,
            '        <viewAllRecords>true</viewAllRecords>',
            '    </objectPermissions>']

for key in sorted(field_perms):
    out += ['    <fieldPermissions>',
            '        <editable>%s</editable>' % ('true' if field_perms[key] else 'false'),
            '        <field>%s</field>' % key,
            '        <readable>true</readable>',
            '    </fieldPermissions>']

for rt in record_types:
    out += ['    <recordTypeVisibilities>',
            '        <recordType>%s</recordType>' % rt,
            '        <visible>true</visible>',
            '    </recordTypeVisibilities>']

for cls in classes:
    out += ['    <classAccesses>',
            '        <apexClass>%s</apexClass>' % cls,
            '        <enabled>true</enabled>',
            '    </classAccesses>']

for pg in pages:
    out += ['    <pageAccesses>',
            '        <apexPage>%s</apexPage>' % pg,
            '        <enabled>true</enabled>',
            '    </pageAccesses>']

for tb in tabs:
    out += ['    <tabSettings>',
            '        <tab>%s</tab>' % tb,
            '        <visibility>Visible</visibility>',
            '    </tabSettings>']

out.append('</PermissionSet>')
open(PS, 'w', encoding='utf-8').write('\n'.join(out) + '\n')
print('objects:', len(obj_perms), 'fields:', len(field_perms), 'classes:', len(classes),
      'pages:', len(pages), 'tabs:', len(tabs), 'recordTypes:', len(record_types))
